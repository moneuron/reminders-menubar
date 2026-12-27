import Foundation
import Observation

@MainActor
@Observable
public final class RemindersStore: RemindersStoreProtocol {
    public private(set) var authorizationStatus: RemindersAuthorizationStatus
    public private(set) var isLoading: Bool = false
    public private(set) var lists: [ListDescriptor] = []
    public private(set) var allReminders: [ReminderSnapshot] = []
    public private(set) var sections: [ReminderSection] = []
    public private(set) var availableTags: [ReminderTag] = []
    public private(set) var filter: ReminderFilter
    public private(set) var defaultListId: String?
    public private(set) var menuBarPresentation: MenuBarPresentation
    public private(set) var lastError: AppError?

    @ObservationIgnored private let repository: any RemindersRepositoryProtocol
    @ObservationIgnored public let preferences: any PreferencesStoreProtocol
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let debounceNanoseconds: UInt64

    @ObservationIgnored private var listsById: [String: ListDescriptor] = [:]
    @ObservationIgnored private var fetchedWithCompleted: Bool = false
    @ObservationIgnored private var hasLoadedOnce: Bool = false
    @ObservationIgnored private var reloadGeneration: UInt64 = 0
    @ObservationIgnored private var activeReloadTask: Task<Void, Never>?
    @ObservationIgnored private var externalChangesTask: Task<Void, Never>?
    @ObservationIgnored private var debouncedReloadTask: Task<Void, Never>?
    @ObservationIgnored private var previewTimerTask: Task<Void, Never>?
    @ObservationIgnored public var onMenuBarPresentationChange: ((MenuBarPresentation) -> Void)?

    public init(
        repository: any RemindersRepositoryProtocol,
        preferences: any PreferencesStoreProtocol,
        now: @escaping @Sendable () -> Date = Date.init,
        calendar: Calendar = .autoupdatingCurrent,
        debounceNanoseconds: UInt64 = 200_000_000
    ) {
        self.repository = repository
        self.preferences = preferences
        self.now = now
        self.calendar = calendar
        self.debounceNanoseconds = debounceNanoseconds
        self.authorizationStatus = repository.authorizationStatus

        let initialSelectedLists = preferences.calendarIdentifiersFilter.map(Set.init)
        let initialSelectedTags = Set(preferences.tagsFilter.map(ReminderTag.init))
        self.filter = ReminderFilter(
            selectedListIds: initialSelectedLists,
            selectedTags: initialSelectedTags,
            showCompleted: preferences.showCompletedReminders,
            groupingMode: preferences.groupingMode
        )
        self.defaultListId = preferences.calendarIdentifierForSaving
        self.menuBarPresentation = MenuBarPresentation(
            icon: preferences.reminderMenuBarIcon,
            hideIconWhenContentIsShown: preferences.hideMenuBarIconWhenContentIsShown,
            hideCounterWhenPreviewIsShown: preferences.hideCounterWhenReminderPreviewIsShown
        )

        preferences.onChange = { [weak self] in
            self?.handlePreferencesChanged()
        }
    }

    public func list(for id: String) -> ListDescriptor? {
        listsById[id]
    }

    public func start() {
        authorizationStatus = repository.authorizationStatus
        startObservingExternalChanges()
        if authorizationStatus == .authorized {
            scheduleReload(immediate: true)
        }
    }

    public func stop() {
        activeReloadTask?.cancel()
        activeReloadTask = nil
        externalChangesTask?.cancel()
        externalChangesTask = nil
        debouncedReloadTask?.cancel()
        debouncedReloadTask = nil
        previewTimerTask?.cancel()
        previewTimerTask = nil
    }

    public func requestAuthorization() async {
        do {
            let granted = try await repository.requestAccess()
            authorizationStatus = repository.authorizationStatus
            if granted {
                lastError = nil
                await reload()
            } else {
                lastError = .notAuthorized
            }
        } catch {
            authorizationStatus = repository.authorizationStatus
            lastError = mapError(error)
        }
    }

    public func reload() async {
        debouncedReloadTask?.cancel()
        debouncedReloadTask = nil
        activeReloadTask?.cancel()

        reloadGeneration &+= 1
        let generation = reloadGeneration

        let task = Task { [weak self] in
            guard let self else { return }
            await self.performReload(generation: generation)
        }
        activeReloadTask = task
        await task.value
    }

    // MARK: - Mutations

    public func createReminder(_ draft: ReminderDraft) async {
        do {
            _ = try await repository.createReminder(draft)
            lastError = nil
            await reload()
        } catch {
            lastError = mapError(error)
        }
    }

    public func updateReminder(id: String, draft: ReminderDraft) async {
        do {
            try await repository.updateReminder(id: id, draft: draft)
            lastError = nil
            await reload()
        } catch {
            lastError = mapError(error)
        }
    }

    public func toggleComplete(reminderId: String, includeSubtasks: Bool) async {
        guard let current = findReminder(id: reminderId, in: allReminders) else {
            lastError = .reminderNotFound(id: reminderId)
            return
        }
        let targetCompleted = !current.isCompleted
        let completionTimestamp = targetCompleted ? now() : nil

        // Optimistic update
        allReminders = updatingReminder(
            id: reminderId,
            in: allReminders,
            applyToSubtasks: includeSubtasks
        ) { item in
            ReminderSnapshot(
                id: item.id,
                calendarId: item.calendarId,
                title: item.title,
                notes: item.notes,
                isCompleted: targetCompleted,
                completionDate: completionTimestamp,
                dueDate: item.dueDate,
                hasTime: item.hasTime,
                priority: item.priority,
                isFlagged: item.isFlagged,
                isUrgent: item.isUrgent,
                tags: item.tags,
                recurrence: item.recurrence,
                recurrenceDescription: item.recurrenceDescription,
                externalLinks: item.externalLinks,
                parentId: item.parentId,
                subtasks: item.subtasks,
                creationDate: item.creationDate,
                lastModifiedDate: completionTimestamp ?? item.lastModifiedDate,
                listOrderIndex: item.listOrderIndex
            )
        }
        recomputeDerivedState()

        do {
            try await repository.setCompleted(
                targetCompleted,
                reminderId: reminderId,
                includeSubtasks: includeSubtasks
            )
            lastError = nil
            await reload()
        } catch {
            lastError = mapError(error)
            await reload()
        }
    }

    public func deleteReminder(id: String) async {
        allReminders = removingReminder(id: id, from: allReminders)
        recomputeDerivedState()

        do {
            try await repository.deleteReminder(id: id)
            lastError = nil
            await reload()
        } catch {
            lastError = mapError(error)
            await reload()
        }
    }

    public func moveReminder(id: String, toListId: String) async {
        do {
            try await repository.moveReminder(id: id, toCalendarId: toListId)
            lastError = nil
            await reload()
        } catch {
            lastError = mapError(error)
        }
    }

    public func setDueDate(_ date: Date?, hasTime: Bool, reminderId: String) async {
        do {
            try await repository.setDueDate(date, hasTime: hasTime, reminderId: reminderId)
            lastError = nil
            await reload()
        } catch {
            lastError = mapError(error)
        }
    }

    public func setPriority(_ priority: ReminderPriority, reminderId: String) async {
        do {
            try await repository.setPriority(priority, reminderId: reminderId)
            lastError = nil
            await reload()
        } catch {
            lastError = mapError(error)
        }
    }

    public func setFlagged(_ isFlagged: Bool, reminderId: String) async {
        do {
            try await repository.setFlagged(isFlagged, reminderId: reminderId)
            lastError = nil
            await reload()
        } catch {
            lastError = mapError(error)
        }
    }

    public func setUrgent(_ isUrgent: Bool, reminderId: String) async {
        do {
            try await repository.setUrgent(isUrgent, reminderId: reminderId)
            lastError = nil
            await reload()
        } catch {
            lastError = mapError(error)
        }
    }

    public func setTags(_ tags: [ReminderTag], reminderId: String) async {
        do {
            try await repository.setTags(tags, reminderId: reminderId)
            lastError = nil
            await reload()
        } catch {
            lastError = mapError(error)
        }
    }

    public func setRecurrence(_ recurrence: ReminderRecurrence, reminderId: String) async {
        do {
            try await repository.setRecurrence(recurrence, reminderId: reminderId)
            lastError = nil
            await reload()
        } catch {
            lastError = mapError(error)
        }
    }

    // MARK: - Filters & Preferences (pure in-memory, no redundant EventKit fetch)

    public func toggleListFilter(listId: String) {
        var current = filter.selectedListIds ?? Set(lists.map(\.id))
        if current.contains(listId) {
            current.remove(listId)
        } else {
            current.insert(listId)
        }
        let allIds = Set(lists.map(\.id))
        if !allIds.isEmpty && current == allIds {
            filter.selectedListIds = nil
            preferences.calendarIdentifiersFilter = nil
        } else {
            filter.selectedListIds = current
            preferences.calendarIdentifiersFilter = lists.map(\.id).filter { current.contains($0) }
        }
        recomputeDerivedState()
    }

    public func selectAllLists() {
        filter.selectedListIds = nil
        preferences.calendarIdentifiersFilter = nil
        recomputeDerivedState()
    }

    public func toggleTagFilter(_ tag: ReminderTag) {
        if filter.selectedTags.contains(tag) {
            filter.selectedTags.remove(tag)
        } else {
            filter.selectedTags.insert(tag)
        }
        preferences.tagsFilter = filter.selectedTags.sorted().map(\.name)
        recomputeDerivedState()
    }

    public func clearTagFilters() {
        filter.selectedTags = []
        preferences.tagsFilter = []
        recomputeDerivedState()
    }

    public func setShowCompleted(_ show: Bool) {
        guard filter.showCompleted != show else { return }
        filter.showCompleted = show
        preferences.showCompletedReminders = show
        if show && !fetchedWithCompleted && authorizationStatus == .authorized {
            scheduleReload(immediate: true)
        } else {
            recomputeDerivedState()
        }
    }

    public func setGroupingMode(_ mode: GroupingMode) {
        guard filter.groupingMode != mode else { return }
        filter.groupingMode = mode
        preferences.groupingMode = mode
        recomputeDerivedState()
    }

    public func setDefaultListId(_ id: String?) {
        defaultListId = id
        preferences.calendarIdentifierForSaving = id
    }

    public func formattedCopyText(for reminderId: String) -> String? {
        guard let reminder = findReminder(id: reminderId, in: allReminders) else {
            return nil
        }
        let text = ReminderCopyFormatter.format(
            reminder: reminder,
            listTitle: listsById[reminder.calendarId]?.title,
            options: preferences.copyPropertyOptions,
            includePropertyNames: preferences.copyIncludePropertyNames,
            calendar: calendar
        )
        return text.isEmpty ? nil : text
    }

    public func dismissError() {
        lastError = nil
    }

    // MARK: - Internal Reload & Recompute

    private func performReload(generation: UInt64) async {
        authorizationStatus = repository.authorizationStatus
        guard authorizationStatus == .authorized else {
            isLoading = false
            return
        }

        isLoading = true
        defer {
            if reloadGeneration == generation {
                isLoading = false
            }
        }

        let includeCompleted = filter.showCompleted
        do {
            let snapshot = try await repository.fetchSnapshot(includeCompleted: includeCompleted)
            guard !Task.isCancelled, reloadGeneration == generation else { return }

            lists = snapshot.lists
            listsById = Dictionary(uniqueKeysWithValues: snapshot.lists.map { ($0.id, $0) })
            allReminders = snapshot.reminders
            availableTags = snapshot.availableTags
            fetchedWithCompleted = includeCompleted
            hasLoadedOnce = true
            lastError = nil

            reconcileSavedFiltersAndDefaultList(with: snapshot)
            recomputeDerivedState()
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, reloadGeneration == generation else { return }
            lastError = mapError(error)
        }
    }

    private func reconcileSavedFiltersAndDefaultList(with snapshot: RemindersFetchSnapshot) {
        // NEVER wipe saved filters when repository returns empty lists (e.g., transient error or unauthorized).
        guard !snapshot.lists.isEmpty else { return }

        let validListIds = Set(snapshot.lists.map(\.id))

        if let selectedListIds = filter.selectedListIds {
            let pruned = selectedListIds.intersection(validListIds)
            if pruned != selectedListIds {
                filter.selectedListIds = pruned
                preferences.calendarIdentifiersFilter = snapshot.lists
                    .map(\.id)
                    .filter { pruned.contains($0) }
            }
        }

        if !snapshot.availableTags.isEmpty && !filter.selectedTags.isEmpty {
            let validTags = Set(snapshot.availableTags)
            let prunedTags = filter.selectedTags.intersection(validTags)
            if prunedTags != filter.selectedTags {
                filter.selectedTags = prunedTags
                preferences.tagsFilter = prunedTags.sorted().map(\.name)
            }
        }

        if let currentDefault = defaultListId, validListIds.contains(currentDefault) {
            // Valid default list preserved.
        } else {
            let fallback = snapshot.lists.first(where: \.isDefault)?.id ?? snapshot.lists.first?.id
            defaultListId = fallback
        }
    }

    private func handlePreferencesChanged() {
        filter.groupingMode = preferences.groupingMode
        if filter.showCompleted != preferences.showCompletedReminders {
            filter.showCompleted = preferences.showCompletedReminders
            if filter.showCompleted && !fetchedWithCompleted && authorizationStatus == .authorized {
                scheduleReload(immediate: true)
                return
            }
        }
        recomputeDerivedState()
    }

    private func recomputeDerivedState() {
        let currentNow = now()
        let sectionOptions = ReminderSectionBuilder.Options(
            filter: filter,
            sortingOrder: preferences.reminderSortingOrder,
            showRemindersWithDueDateOnTop: preferences.showRemindersWithDueDateOnTop,
            sortRemindersByFlagAndPriority: preferences.sortRemindersByFlagAndPriority
        )
        sections = ReminderSectionBuilder.buildSections(
            reminders: allReminders,
            lists: lists,
            options: sectionOptions,
            now: currentNow,
            calendar: calendar
        )

        let menuBarConfig = MenuBarPresentationBuilder.Configuration(
            icon: preferences.reminderMenuBarIcon,
            counterType: preferences.menuBarCounterType,
            filterByCalendar: preferences.filterMenuBarContentByCalendar,
            hideIconWhenContentIsShown: preferences.hideMenuBarIconWhenContentIsShown,
            previewEnabled: preferences.menuBarReminderPreviewEnabled,
            previewTimeAhead: preferences.menuBarReminderPreviewTimeAhead,
            previewMaxLength: preferences.menuBarReminderPreviewMaxLength,
            hideCounterWhenPreviewIsShown: preferences.hideCounterWhenReminderPreviewIsShown,
            previewShowTodayReminders: preferences.menuBarReminderPreviewShowTodayReminders
        )
        let menuResult = MenuBarPresentationBuilder.build(
            reminders: allReminders,
            selectedListIds: filter.selectedListIds,
            configuration: menuBarConfig,
            now: currentNow,
            calendar: calendar
        )
        if menuBarPresentation != menuResult.presentation {
            menuBarPresentation = menuResult.presentation
            onMenuBarPresentationChange?(menuResult.presentation)
        }
        schedulePreviewTimer(fireDate: menuResult.nextTransitionDate, now: currentNow)
    }

    private func startObservingExternalChanges() {
        externalChangesTask?.cancel()
        let stream = repository.externalChangesStream()
        externalChangesTask = Task { [weak self] in
            for await _ in stream {
                guard !Task.isCancelled, let self else { break }
                self.scheduleReload(immediate: false)
            }
        }
    }

    private func scheduleReload(immediate: Bool) {
        debouncedReloadTask?.cancel()
        let delay = immediate ? 0 : debounceNanoseconds
        debouncedReloadTask = Task { [weak self] in
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            guard !Task.isCancelled, let self else { return }
            await self.reload()
        }
    }

    private func schedulePreviewTimer(fireDate: Date?, now currentNow: Date) {
        previewTimerTask?.cancel()
        previewTimerTask = nil

        guard hasLoadedOnce, let fireDate else { return }
        let interval = max(0.5, fireDate.timeIntervalSince(currentNow) + 0.5)
        let nanos = UInt64(min(interval, 86_400) * 1_000_000_000)

        previewTimerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: nanos)
            guard !Task.isCancelled, let self else { return }
            self.recomputeDerivedState()
        }
    }

    // MARK: - Recursive Reminder Tree Helpers

    private func findReminder(id: String, in items: [ReminderSnapshot]) -> ReminderSnapshot? {
        for item in items {
            if item.id == id { return item }
            if let found = findReminder(id: id, in: item.subtasks) {
                return found
            }
        }
        return nil
    }

    private func updatingReminder(
        id: String,
        in items: [ReminderSnapshot],
        applyToSubtasks: Bool,
        transform: (ReminderSnapshot) -> ReminderSnapshot
    ) -> [ReminderSnapshot] {
        items.map { item in
            if item.id == id {
                let updatedSubtasks = applyToSubtasks
                    ? item.subtasks.map(transform)
                    : item.subtasks
                let base = transform(item)
                return ReminderSnapshot(
                    id: base.id,
                    calendarId: base.calendarId,
                    title: base.title,
                    notes: base.notes,
                    isCompleted: base.isCompleted,
                    completionDate: base.completionDate,
                    dueDate: base.dueDate,
                    hasTime: base.hasTime,
                    priority: base.priority,
                    isFlagged: base.isFlagged,
                    isUrgent: base.isUrgent,
                    tags: base.tags,
                    recurrence: base.recurrence,
                    recurrenceDescription: base.recurrenceDescription,
                    externalLinks: base.externalLinks,
                    parentId: base.parentId,
                    subtasks: updatedSubtasks,
                    creationDate: base.creationDate,
                    lastModifiedDate: base.lastModifiedDate,
                    listOrderIndex: base.listOrderIndex
                )
            }
            guard !item.subtasks.isEmpty else { return item }
            let newSubtasks = updatingReminder(
                id: id,
                in: item.subtasks,
                applyToSubtasks: applyToSubtasks,
                transform: transform
            )
            return ReminderSnapshot(
                id: item.id,
                calendarId: item.calendarId,
                title: item.title,
                notes: item.notes,
                isCompleted: item.isCompleted,
                completionDate: item.completionDate,
                dueDate: item.dueDate,
                hasTime: item.hasTime,
                priority: item.priority,
                isFlagged: item.isFlagged,
                isUrgent: item.isUrgent,
                tags: item.tags,
                recurrence: item.recurrence,
                recurrenceDescription: item.recurrenceDescription,
                externalLinks: item.externalLinks,
                parentId: item.parentId,
                subtasks: newSubtasks,
                creationDate: item.creationDate,
                lastModifiedDate: item.lastModifiedDate,
                listOrderIndex: item.listOrderIndex
            )
        }
    }

    private func removingReminder(id: String, from items: [ReminderSnapshot]) -> [ReminderSnapshot] {
        items.compactMap { item in
            if item.id == id { return nil }
            guard !item.subtasks.isEmpty else { return item }
            let remainingSubtasks = removingReminder(id: id, from: item.subtasks)
            return ReminderSnapshot(
                id: item.id,
                calendarId: item.calendarId,
                title: item.title,
                notes: item.notes,
                isCompleted: item.isCompleted,
                completionDate: item.completionDate,
                dueDate: item.dueDate,
                hasTime: item.hasTime,
                priority: item.priority,
                isFlagged: item.isFlagged,
                isUrgent: item.isUrgent,
                tags: item.tags,
                recurrence: item.recurrence,
                recurrenceDescription: item.recurrenceDescription,
                externalLinks: item.externalLinks,
                parentId: item.parentId,
                subtasks: remainingSubtasks,
                creationDate: item.creationDate,
                lastModifiedDate: item.lastModifiedDate,
                listOrderIndex: item.listOrderIndex
            )
        }
    }

    private func mapError(_ error: Error) -> AppError {
        if let appError = error as? AppError {
            return appError
        }
        return .saveFailed(error.localizedDescription)
    }
}
