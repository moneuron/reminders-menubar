import Foundation
import Observation
import RemindersCore

@MainActor
@Observable
public final class SamplePreferencesStore: PreferencesStoreProtocol {
    public var menuBarDisplayMode: MenuBarDisplayMode = .iconAndCount { didSet { onChange?() } }
    public var calendarIdentifierForSaving: String? = "list-personal" { didSet { onChange?() } }
    public var calendarIdentifiersFilter: [String]? = nil { didSet { onChange?() } }
    public var tagsFilter: [String] = [] { didSet { onChange?() } }
    public var groupingMode: GroupingMode = .schedule { didSet { onChange?() } }
    public var showCompletedReminders: Bool = false { didSet { onChange?() } }
    public var reduceTransparency: Bool = false { didSet { onChange?() } }
    public var isTransparencyEnabled: Bool { !reduceTransparency }
    public var onChange: (() -> Void)?

    public init() {}
}

@MainActor
@Observable
public final class SampleLaunchAtLoginController: LaunchAtLoginControlling {
    public var status: LaunchAtLoginStatus = .disabled
    public var isEnabled: Bool { status == .enabled }
    public var lastErrorMessage: String?

    public init(status: LaunchAtLoginStatus = .disabled, lastErrorMessage: String? = nil) {
        self.status = status
        self.lastErrorMessage = lastErrorMessage
    }

    public func refresh() {}

    public func setEnabled(_ enabled: Bool) {
        lastErrorMessage = nil
        status = enabled ? .enabled : .disabled
    }

    public func openSystemSettings() {}
}

@MainActor
@Observable
public final class SampleRemindersStore: RemindersStoreProtocol {
    public var authorizationStatus: RemindersAuthorizationStatus = .authorized
    public var isLoading: Bool = false
    public var lists: [ListDescriptor]
    public var allReminders: [ReminderSnapshot]
    public var sections: [ReminderSection] = []
    public var availableTags: [ReminderTag] = []
    public var filter: ReminderFilter = ReminderFilter()
    public var defaultListId: String? = "list-personal"
    public var menuBarPresentation: MenuBarPresentation = MenuBarPresentation()
    public var lastError: AppError?
    public var pendingCompletionUndo: CompletionUndoRecord?

    private let preferences: any PreferencesStoreProtocol
    private var listsById: [String: ListDescriptor] = [:]
    private var undoDismissTask: Task<Void, Never>?

    public init(
        preferences: any PreferencesStoreProtocol = SamplePreferencesStore(),
        lists: [ListDescriptor]? = nil,
        reminders: [ReminderSnapshot]? = nil
    ) {
        self.preferences = preferences
        self.lists = lists ?? Self.makeSampleLists()
        self.allReminders = reminders ?? Self.makeSampleReminders()
        self.listsById = Dictionary(uniqueKeysWithValues: self.lists.map { ($0.id, $0) })
        self.defaultListId = preferences.calendarIdentifierForSaving ?? self.lists.first(where: \.isDefault)?.id ?? self.lists.first?.id
        self.filter = ReminderFilter(
            selectedListIds: preferences.calendarIdentifiersFilter.map(Set.init),
            selectedTags: Set(preferences.tagsFilter.map(ReminderTag.init)),
            showCompleted: preferences.showCompletedReminders,
            groupingMode: preferences.groupingMode
        )
        rebuildDerivedState()
    }

    public func list(for id: String) -> ListDescriptor? {
        listsById[id]
    }

    public func start() {}

    public func stop() {
        undoDismissTask?.cancel()
        undoDismissTask = nil
    }

    public func requestAuthorization() async {
        authorizationStatus = .authorized
        rebuildDerivedState()
    }

    public func reload() async {
        isLoading = true
        rebuildDerivedState()
        isLoading = false
    }

    public func createReminder(_ draft: ReminderDraft) async {
        let newItem = ReminderSnapshot(
            id: "rem-\(UUID().uuidString)",
            calendarId: draft.calendarId,
            title: draft.title,
            notes: draft.notes,
            isCompleted: false,
            dueDate: draft.dueDate,
            hasTime: draft.hasTime,
            priority: draft.priority,
            isFlagged: draft.isFlagged,
            isUrgent: draft.isUrgent,
            tags: draft.tags,
            recurrence: draft.recurrence,
            creationDate: Date(),
            lastModifiedDate: Date()
        )
        allReminders.append(newItem)
        rebuildDerivedState()
    }

    public func updateReminder(id: String, draft: ReminderDraft) async {
        mutateReminder(id: id) { existing in
            applying(draft: draft, to: existing)
        }
    }

    public func toggleComplete(reminderId: String, includeSubtasks: Bool) async {
        guard let existing = findReminder(id: reminderId, in: allReminders) else { return }
        let previousStates = collectCompletionStates(from: existing, includeSubtasks: includeSubtasks)
        let nextCompleted = !existing.isCompleted

        mutateReminder(id: reminderId) { current in
            let updatedSubtasks = includeSubtasks
                ? current.subtasks.map { child in
                    Self.copying(child, isCompleted: nextCompleted, completionDate: nextCompleted ? Date() : nil)
                }
                : current.subtasks
            return Self.copying(
                current,
                isCompleted: nextCompleted,
                completionDate: nextCompleted ? Date() : nil,
                subtasks: updatedSubtasks
            )
        }

        undoDismissTask?.cancel()
        let record = CompletionUndoRecord(
            reminderId: existing.id,
            title: existing.title,
            didComplete: nextCompleted,
            previousStates: previousStates
        )
        pendingCompletionUndo = record
        let recordId = record.id
        undoDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, let self else { return }
            if self.pendingCompletionUndo?.id == recordId {
                self.pendingCompletionUndo = nil
                self.undoDismissTask = nil
            }
        }
    }

    public func undoLastCompletion() async {
        guard let record = pendingCompletionUndo else { return }
        dismissCompletionUndo()
        let statesById = Dictionary(uniqueKeysWithValues: record.previousStates.map { ($0.reminderId, $0.wasCompleted) })
        allReminders = restoringCompletionStates(in: allReminders, statesById: statesById)
        rebuildDerivedState()
    }

    public func dismissCompletionUndo() {
        undoDismissTask?.cancel()
        undoDismissTask = nil
        pendingCompletionUndo = nil
    }

    public func deleteReminder(id: String) async {
        allReminders = removing(id: id, from: allReminders)
        rebuildDerivedState()
    }

    public func moveReminder(id: String, toListId: String) async {
        mutateReminder(id: id) { existing in
            var draft = ReminderDraft(from: existing)
            draft.calendarId = toListId
            return applying(draft: draft, to: existing)
        }
    }

    public func setDueDate(_ date: Date?, hasTime: Bool, reminderId: String) async {
        mutateReminder(id: reminderId) { existing in
            var draft = ReminderDraft(from: existing)
            draft.dueDate = date
            draft.hasTime = date != nil ? hasTime : false
            if date == nil {
                draft.recurrence = .none
                draft.isUrgent = false
            }
            return applying(draft: draft, to: existing)
        }
    }

    public func setPriority(_ priority: ReminderPriority, reminderId: String) async {
        mutateReminder(id: reminderId) { existing in
            var draft = ReminderDraft(from: existing)
            draft.priority = priority
            return applying(draft: draft, to: existing)
        }
    }

    public func setFlagged(_ isFlagged: Bool, reminderId: String) async {
        mutateReminder(id: reminderId) { existing in
            var draft = ReminderDraft(from: existing)
            draft.isFlagged = isFlagged
            return applying(draft: draft, to: existing)
        }
    }

    public func setUrgent(_ isUrgent: Bool, reminderId: String) async {
        mutateReminder(id: reminderId) { existing in
            var draft = ReminderDraft(from: existing)
            draft.isUrgent = isUrgent
            if isUrgent && (!draft.hasTime || draft.dueDate == nil) {
                draft.dueDate = ReminderDateFormatter.nextExactHour(from: draft.dueDate ?? Date())
                draft.hasTime = true
            }
            return applying(draft: draft, to: existing)
        }
    }

    public func setTags(_ tags: [ReminderTag], reminderId: String) async {
        mutateReminder(id: reminderId) { existing in
            var draft = ReminderDraft(from: existing)
            draft.tags = tags
            return applying(draft: draft, to: existing)
        }
    }

    public func setRecurrence(_ recurrence: ReminderRecurrence, reminderId: String) async {
        mutateReminder(id: reminderId) { existing in
            var draft = ReminderDraft(from: existing)
            draft.recurrence = recurrence
            return applying(draft: draft, to: existing)
        }
    }

    public func toggleListFilter(listId: String) {
        let allIds = Set(lists.map(\.id))
        var current = filter.selectedListIds ?? allIds
        if current.contains(listId) {
            current.remove(listId)
        } else {
            current.insert(listId)
        }
        filter.selectedListIds = current == allIds ? nil : current
        rebuildDerivedState()
    }

    public func selectAllLists() {
        filter.selectedListIds = nil
        rebuildDerivedState()
    }

    public func toggleTagFilter(_ tag: ReminderTag) {
        if filter.selectedTags.contains(tag) {
            filter.selectedTags.remove(tag)
        } else {
            filter.selectedTags.insert(tag)
        }
        rebuildDerivedState()
    }

    public func clearTagFilters() {
        filter.selectedTags.removeAll()
        rebuildDerivedState()
    }

    public func setShowCompleted(_ show: Bool) {
        filter.showCompleted = show
        preferences.showCompletedReminders = show
        rebuildDerivedState()
    }

    public func setGroupingMode(_ mode: GroupingMode) {
        filter.groupingMode = mode
        preferences.groupingMode = mode
        rebuildDerivedState()
    }

    public func setDefaultListId(_ id: String?) {
        defaultListId = id
        preferences.calendarIdentifierForSaving = id
    }

    public func formattedCopyText(for reminderId: String) -> String? {
        guard let reminder = findReminder(id: reminderId, in: allReminders) else { return nil }
        let text = ReminderCopyFormatter.format(reminder: reminder)
        return text.isEmpty ? nil : text
    }

    public func dismissError() {
        lastError = nil
    }

    // MARK: - Helpers

    private func collectCompletionStates(
        from item: ReminderSnapshot,
        includeSubtasks: Bool
    ) -> [ReminderCompletionState] {
        var states = [ReminderCompletionState(reminderId: item.id, wasCompleted: item.isCompleted)]
        if includeSubtasks {
            for child in item.subtasks {
                states.append(contentsOf: collectCompletionStates(from: child, includeSubtasks: true))
            }
        }
        return states
    }

    private func restoringCompletionStates(
        in items: [ReminderSnapshot],
        statesById: [String: Bool]
    ) -> [ReminderSnapshot] {
        items.map { item in
            let restoredSubs = item.subtasks.isEmpty
                ? item.subtasks
                : restoringCompletionStates(in: item.subtasks, statesById: statesById)
            if let wasCompleted = statesById[item.id] {
                return Self.copying(
                    item,
                    isCompleted: wasCompleted,
                    completionDate: wasCompleted ? (item.completionDate ?? Date()) : nil,
                    subtasks: restoredSubs
                )
            }
            return Self.copying(item, isCompleted: item.isCompleted, completionDate: item.completionDate, subtasks: restoredSubs)
        }
    }

    private static func copying(
        _ item: ReminderSnapshot,
        isCompleted: Bool,
        completionDate: Date?,
        subtasks: [ReminderSnapshot]? = nil
    ) -> ReminderSnapshot {
        ReminderSnapshot(
            id: item.id,
            calendarId: item.calendarId,
            title: item.title,
            notes: item.notes,
            isCompleted: isCompleted,
            completionDate: completionDate,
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
            subtasks: subtasks ?? item.subtasks,
            creationDate: item.creationDate,
            lastModifiedDate: Date(),
            listOrderIndex: item.listOrderIndex
        )
    }

    private func mutateReminder(id: String, transform: (ReminderSnapshot) -> ReminderSnapshot) {
        allReminders = mapping(id: id, in: allReminders, transform: transform)
        rebuildDerivedState()
    }

    private func mapping(
        id: String,
        in items: [ReminderSnapshot],
        transform: (ReminderSnapshot) -> ReminderSnapshot
    ) -> [ReminderSnapshot] {
        items.map { item in
            if item.id == id {
                return transform(item)
            }
            if !item.subtasks.isEmpty {
                let updatedChildren = mapping(id: id, in: item.subtasks, transform: transform)
                return Self.copying(item, isCompleted: item.isCompleted, completionDate: item.completionDate, subtasks: updatedChildren)
            }
            return item
        }
    }

    private func removing(id: String, from items: [ReminderSnapshot]) -> [ReminderSnapshot] {
        items.compactMap { item in
            if item.id == id { return nil }
            if !item.subtasks.isEmpty {
                return Self.copying(
                    item,
                    isCompleted: item.isCompleted,
                    completionDate: item.completionDate,
                    subtasks: removing(id: id, from: item.subtasks)
                )
            }
            return item
        }
    }

    private func findReminder(id: String, in items: [ReminderSnapshot]) -> ReminderSnapshot? {
        for item in items {
            if item.id == id { return item }
            if let child = findReminder(id: id, in: item.subtasks) { return child }
        }
        return nil
    }

    private func applying(draft: ReminderDraft, to existing: ReminderSnapshot) -> ReminderSnapshot {
        ReminderSnapshot(
            id: existing.id,
            calendarId: draft.calendarId,
            title: draft.title,
            notes: draft.notes,
            isCompleted: existing.isCompleted,
            completionDate: existing.completionDate,
            dueDate: draft.dueDate,
            hasTime: draft.hasTime,
            priority: draft.priority,
            isFlagged: draft.isFlagged,
            isUrgent: draft.isUrgent,
            tags: draft.tags,
            recurrence: draft.recurrence,
            recurrenceDescription: draft.recurrence == .custom ? existing.recurrenceDescription : nil,
            externalLinks: existing.externalLinks,
            parentId: existing.parentId,
            subtasks: existing.subtasks,
            creationDate: existing.creationDate,
            lastModifiedDate: Date(),
            listOrderIndex: existing.listOrderIndex
        )
    }

    private func rebuildDerivedState() {
        var tags = Set<ReminderTag>()
        for item in allReminders {
            tags.formUnion(item.tags)
            for child in item.subtasks {
                tags.formUnion(child.tags)
            }
        }
        availableTags = tags.sorted()

        let now = Date()
        let calendar = Calendar.autoupdatingCurrent
        sections = ReminderSectionBuilder.buildSections(
            reminders: allReminders,
            lists: lists,
            filter: filter,
            now: now,
            calendar: calendar
        )

        menuBarPresentation = MenuBarPresentationBuilder.build(
            reminders: allReminders,
            selectedListIds: filter.selectedListIds,
            displayMode: preferences.menuBarDisplayMode,
            now: now,
            calendar: calendar
        ).presentation
    }

    public static func makeSampleLists() -> [ListDescriptor] {
        [
            ListDescriptor(
                id: "list-personal",
                title: "Reminders",
                sourceTitle: "iCloud",
                color: RGBAColor(red: 0.0, green: 0.478, blue: 1.0),
                isDefault: true
            ),
            ListDescriptor(
                id: "list-work-icloud",
                title: "Work",
                sourceTitle: "iCloud",
                color: RGBAColor(red: 1.0, green: 0.584, blue: 0.0)
            ),
            ListDescriptor(
                id: "list-work-exchange",
                title: "Work",
                sourceTitle: "Exchange",
                color: RGBAColor(red: 0.686, green: 0.322, blue: 0.871)
            ),
            ListDescriptor(
                id: "list-groceries",
                title: "Groceries",
                sourceTitle: "iCloud",
                color: RGBAColor(red: 0.204, green: 0.780, blue: 0.349)
            )
        ]
    }

    public static func makeSampleReminders() -> [ReminderSnapshot] {
        let cal = Calendar.autoupdatingCurrent
        let now = Date()
        let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: now))
        let today3pm = cal.date(bySettingHour: 15, minute: 0, second: 0, of: now)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))
        let nextWeek = cal.date(byAdding: .day, value: 8, to: cal.startOfDay(for: now))

        return [
            ReminderSnapshot(
                id: "sample-1",
                calendarId: "list-work-icloud",
                title: "Send Q2 design review notes",
                notes: "Include SwiftPM migration timeline and icon preview.",
                dueDate: yesterday,
                hasTime: false,
                priority: .high,
                isFlagged: true,
                tags: [ReminderTag("work"), ReminderTag("review")],
                externalLinks: [ExternalLink(url: URL(string: "https://developer.apple.com")!, source: .attached)]
            ),
            ReminderSnapshot(
                id: "sample-2",
                calendarId: "list-personal",
                title: "Dentist appointment",
                dueDate: today3pm,
                hasTime: true,
                isUrgent: true,
                tags: [ReminderTag("health")]
            ),
            ReminderSnapshot(
                id: "sample-3",
                calendarId: "list-groceries",
                title: "Weekly groceries",
                dueDate: cal.startOfDay(for: now),
                hasTime: false,
                recurrence: .weekly,
                subtasks: [
                    ReminderSnapshot(id: "sample-3a", calendarId: "list-groceries", title: "Oat milk", parentId: "sample-3"),
                    ReminderSnapshot(id: "sample-3b", calendarId: "list-groceries", title: "Sourdough bread", isCompleted: true, parentId: "sample-3")
                ]
            ),
            ReminderSnapshot(
                id: "sample-4",
                calendarId: "list-work-exchange",
                title: "Review Café menu PDF",
                notes: "Check allergen labels before publishing.",
                dueDate: tomorrow,
                hasTime: false,
                priority: .medium,
                tags: [ReminderTag("review")]
            ),
            ReminderSnapshot(
                id: "sample-5",
                calendarId: "list-personal",
                title: "Renew passport",
                dueDate: nextWeek,
                hasTime: false,
                recurrence: .custom,
                recurrenceDescription: "Every 10 years"
            ),
            ReminderSnapshot(
                id: "sample-6",
                calendarId: "list-personal",
                title: "Organize desktop screenshots",
                notes: "Archive old mockups."
            ),
            ReminderSnapshot(
                id: "sample-7",
                calendarId: "list-personal",
                title: "Pay electricity bill",
                isCompleted: true,
                completionDate: yesterday,
                dueDate: yesterday
            )
        ]
    }
}
