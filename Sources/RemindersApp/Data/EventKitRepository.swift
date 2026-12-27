import AppKit
import EventKit
import Foundation
import RemindersCore

/// EventKit-backed implementation of `RemindersRepositoryProtocol`.
/// Runs EventKit fetches and ReminderKit commits on a dedicated actor so UI never blocks,
/// converting all EventKit objects into pure `Sendable` snapshots before leaving the actor.
public actor EventKitRepository: RemindersRepositoryProtocol {
    private let eventStore = EKEventStore()
    private static let linkDetector: NSDataDetector? = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue
    )

    public init() {}

    public nonisolated var authorizationStatus: RemindersAuthorizationStatus {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess:
            return .authorized
        case .notDetermined:
            return .notDetermined
        case .denied, .writeOnly:
            return .denied
        case .restricted:
            return .restricted
        @unknown default:
            return .denied
        }
    }

    public func requestAccess() async throws -> Bool {
        try await eventStore.requestFullAccessToReminders()
    }

    public func fetchSnapshot(includeCompleted: Bool) async throws -> RemindersFetchSnapshot {
        guard authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }

        let calendars = eventStore.calendars(for: .reminder)
        let defaultCalendarId = eventStore.defaultCalendarForNewReminders()?.calendarIdentifier

        var lists: [ListDescriptor] = []
        lists.reserveCapacity(calendars.count)

        var orderingByCalendarId: [String: [String: Int]] = [:]
        for calendar in calendars {
            lists.append(Self.makeListDescriptor(from: calendar, defaultCalendarId: defaultCalendarId))
            if let ordering = ReminderKitBridge.readReminderOrdering(from: calendar) {
                var lookup: [String: Int] = [:]
                lookup.reserveCapacity(ordering.count)
                for (index, uuid) in ordering.enumerated() {
                    lookup[uuid] = index
                }
                orderingByCalendarId[calendar.calendarIdentifier] = lookup
            }
        }

        let predicate: NSPredicate
        if includeCompleted {
            predicate = eventStore.predicateForReminders(in: nil)
        } else {
            predicate = eventStore.predicateForIncompleteReminders(
                withDueDateStarting: nil,
                ending: nil,
                calendars: nil
            )
        }

        let capturedOrderings = orderingByCalendarId
        let flatSnapshots: [ReminderSnapshot] = await withCheckedContinuation { continuation in
            eventStore.fetchReminders(matching: predicate) { ekReminders in
                let converted = (ekReminders ?? []).map { reminder in
                    Self.makeSnapshot(
                        from: reminder,
                        orderLookup: capturedOrderings[reminder.calendar.calendarIdentifier]
                    )
                }
                continuation.resume(returning: converted)
            }
        }

        var allTags: Set<ReminderTag> = []
        for snapshot in flatSnapshots {
            allTags.formUnion(snapshot.tags)
        }

        let hierarchical = Self.buildHierarchy(from: flatSnapshots)
        return RemindersFetchSnapshot(
            lists: lists,
            reminders: hierarchical,
            availableTags: allTags.sorted()
        )
    }

    public func createReminder(_ draft: ReminderDraft) async throws -> String {
        guard authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }
        guard let calendar = eventStore.calendar(withIdentifier: draft.calendarId) else {
            throw AppError.listNotFound(id: draft.calendarId)
        }

        let ekReminder = EKReminder(eventStore: eventStore)
        ekReminder.calendar = calendar
        Self.applyPublicFields(from: draft, to: ekReminder, isNew: true)

        do {
            try eventStore.save(ekReminder, commit: true)
        } catch {
            throw AppError.saveFailed(error.localizedDescription)
        }

        let identifier = ekReminder.calendarItemIdentifier
        let privateMutations = ReminderPrivateMutations(
            tags: draft.tags.isEmpty ? nil : draft.tags,
            isFlagged: draft.isFlagged ? true : nil,
            isUrgent: draft.isUrgent ? true : nil
        )
        if !privateMutations.isEmpty {
            let persisted = (eventStore.calendarItem(withIdentifier: identifier) as? EKReminder) ?? ekReminder
            try ReminderKitBridge.apply(privateMutations, to: persisted)
        }

        return identifier
    }

    public func updateReminder(id: String, draft: ReminderDraft) async throws {
        guard authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }
        let ekReminder = try fetchEKReminder(id: id)
        guard let calendar = eventStore.calendar(withIdentifier: draft.calendarId) else {
            throw AppError.listNotFound(id: draft.calendarId)
        }

        ekReminder.calendar = calendar
        Self.applyPublicFields(from: draft, to: ekReminder, isNew: false)

        do {
            try eventStore.save(ekReminder, commit: true)
        } catch {
            throw AppError.saveFailed(error.localizedDescription)
        }

        let persisted = (eventStore.calendarItem(withIdentifier: id) as? EKReminder) ?? ekReminder
        try ReminderKitBridge.apply(
            ReminderPrivateMutations(
                tags: draft.tags,
                isFlagged: draft.isFlagged,
                isUrgent: draft.isUrgent
            ),
            to: persisted
        )
    }

    public func setCompleted(_ isCompleted: Bool, reminderId: String, includeSubtasks: Bool) async throws {
        guard authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }
        let ekReminder = try fetchEKReminder(id: reminderId)
        ekReminder.isCompleted = isCompleted

        do {
            try eventStore.save(ekReminder, commit: !includeSubtasks)
            if includeSubtasks {
                let predicate = eventStore.predicateForReminders(in: [ekReminder.calendar])
                let siblings: [EKReminder] = await withCheckedContinuation { continuation in
                    // Safe because we never leave the actor before consuming on completion.
                    nonisolated(unsafe) var fetched: [EKReminder] = []
                    eventStore.fetchReminders(matching: predicate) { result in
                        fetched = result ?? []
                        continuation.resume(returning: fetched)
                    }
                }
                for child in siblings where ReminderKitBridge.readMetadata(from: child).parentId == reminderId {
                    child.isCompleted = isCompleted
                    try eventStore.save(child, commit: false)
                }
                try eventStore.commit()
            }
        } catch {
            throw AppError.saveFailed(error.localizedDescription)
        }
    }

    public func deleteReminder(id: String) async throws {
        guard authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }
        let ekReminder = try fetchEKReminder(id: id)
        do {
            try eventStore.remove(ekReminder, commit: true)
        } catch {
            throw AppError.deleteFailed(error.localizedDescription)
        }
    }

    public func moveReminder(id: String, toCalendarId: String) async throws {
        guard authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }
        let ekReminder = try fetchEKReminder(id: id)
        guard let targetCalendar = eventStore.calendar(withIdentifier: toCalendarId) else {
            throw AppError.listNotFound(id: toCalendarId)
        }
        ekReminder.calendar = targetCalendar
        do {
            try eventStore.save(ekReminder, commit: true)
        } catch {
            throw AppError.saveFailed(error.localizedDescription)
        }
    }

    public func setDueDate(_ date: Date?, hasTime: Bool, reminderId: String) async throws {
        guard authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }
        let ekReminder = try fetchEKReminder(id: reminderId)
        Self.replaceDueDateAndAlarms(on: ekReminder, date: date, hasTime: hasTime)
        do {
            try eventStore.save(ekReminder, commit: true)
        } catch {
            throw AppError.saveFailed(error.localizedDescription)
        }
    }

    public func setPriority(_ priority: ReminderPriority, reminderId: String) async throws {
        guard authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }
        let ekReminder = try fetchEKReminder(id: reminderId)
        ekReminder.priority = priority.rawValue
        do {
            try eventStore.save(ekReminder, commit: true)
        } catch {
            throw AppError.saveFailed(error.localizedDescription)
        }
    }

    public func setFlagged(_ isFlagged: Bool, reminderId: String) async throws {
        guard authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }
        let ekReminder = try fetchEKReminder(id: reminderId)
        try ReminderKitBridge.apply(ReminderPrivateMutations(isFlagged: isFlagged), to: ekReminder)
    }

    public func setUrgent(_ isUrgent: Bool, reminderId: String) async throws {
        guard authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }
        let ekReminder = try fetchEKReminder(id: reminderId)
        try ReminderKitBridge.apply(ReminderPrivateMutations(isUrgent: isUrgent), to: ekReminder)
    }

    public func setTags(_ tags: [ReminderTag], reminderId: String) async throws {
        guard authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }
        let ekReminder = try fetchEKReminder(id: reminderId)
        try ReminderKitBridge.apply(ReminderPrivateMutations(tags: tags), to: ekReminder)
    }

    public func setRecurrence(_ recurrence: ReminderRecurrence, reminderId: String) async throws {
        guard authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }
        let ekReminder = try fetchEKReminder(id: reminderId)
        Self.applyRecurrence(recurrence, to: ekReminder)
        do {
            try eventStore.save(ekReminder, commit: true)
        } catch {
            throw AppError.saveFailed(error.localizedDescription)
        }
    }

    public nonisolated func externalChangesStream() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let center = NotificationCenter.default
            let storeToken = center.addObserver(
                forName: .EKEventStoreChanged,
                object: nil,
                queue: nil
            ) { _ in
                continuation.yield(())
            }
            let dayToken = center.addObserver(
                forName: .NSCalendarDayChanged,
                object: nil,
                queue: nil
            ) { _ in
                continuation.yield(())
            }

            nonisolated(unsafe) let capturedStoreToken = storeToken
            nonisolated(unsafe) let capturedDayToken = dayToken
            continuation.onTermination = { _ in
                center.removeObserver(capturedStoreToken)
                center.removeObserver(capturedDayToken)
            }
        }
    }

    // MARK: - Private Mapping Helpers

    private func fetchEKReminder(id: String) throws -> EKReminder {
        guard let reminder = eventStore.calendarItem(withIdentifier: id) as? EKReminder else {
            throw AppError.reminderNotFound(id: id)
        }
        return reminder
    }

    private static func makeListDescriptor(
        from calendar: EKCalendar,
        defaultCalendarId: String?
    ) -> ListDescriptor {
        let color = rgbaColor(from: calendar.color)
        let sourceTitle = calendar.source?.title
        return ListDescriptor(
            id: calendar.calendarIdentifier,
            title: calendar.title,
            sourceTitle: sourceTitle,
            color: color,
            isDefault: calendar.calendarIdentifier == defaultCalendarId,
            allowsContentModifications: calendar.allowsContentModifications
        )
    }

    private static func rgbaColor(from nsColor: NSColor?) -> RGBAColor {
        guard let nsColor,
              let rgb = nsColor.usingColorSpace(.sRGB) else {
            return .defaultBlue
        }
        return RGBAColor(
            red: Double(rgb.redComponent),
            green: Double(rgb.greenComponent),
            blue: Double(rgb.blueComponent),
            alpha: Double(rgb.alphaComponent)
        )
    }

    private static func makeSnapshot(
        from reminder: EKReminder,
        orderLookup: [String: Int]?
    ) -> ReminderSnapshot {
        let metadata = ReminderKitBridge.readMetadata(from: reminder)
        let (recurrence, recurrenceDescription) = mapRecurrence(from: reminder.recurrenceRules)
        let dueDate = reminder.dueDateComponents?.date
        let hasTime = reminder.dueDateComponents?.hour != nil
        let title = reminder.title ?? ""
        let notes = reminder.notes
        let links = extractExternalLinks(
            attachedUrl: metadata.attachedUrl,
            mailUrl: metadata.mailUrl,
            title: title,
            notes: notes
        )

        return ReminderSnapshot(
            id: reminder.calendarItemIdentifier,
            calendarId: reminder.calendar.calendarIdentifier,
            title: title,
            notes: notes,
            isCompleted: reminder.isCompleted,
            completionDate: reminder.completionDate,
            dueDate: dueDate,
            hasTime: hasTime,
            priority: ReminderPriority.fromEventKitRawValue(reminder.priority),
            isFlagged: metadata.isFlagged,
            isUrgent: metadata.isUrgent,
            tags: metadata.tags,
            recurrence: recurrence,
            recurrenceDescription: recurrenceDescription,
            externalLinks: links,
            parentId: metadata.parentId,
            subtasks: [],
            creationDate: reminder.creationDate,
            lastModifiedDate: reminder.lastModifiedDate,
            listOrderIndex: orderLookup?[reminder.calendarItemIdentifier]
        )
    }

    private static func buildHierarchy(from flat: [ReminderSnapshot]) -> [ReminderSnapshot] {
        let allIds = Set(flat.map(\.id))
        let childrenByParent = Dictionary(grouping: flat.filter { $0.parentId != nil }, by: { $0.parentId! })
        let topLevel = flat.filter { snapshot in
            guard let parentId = snapshot.parentId else { return true }
            return !allIds.contains(parentId)
        }

        return topLevel.map { parent in
            let children = childrenByParent[parent.id] ?? []
            guard !children.isEmpty else { return parent }
            return ReminderSnapshot(
                id: parent.id,
                calendarId: parent.calendarId,
                title: parent.title,
                notes: parent.notes,
                isCompleted: parent.isCompleted,
                completionDate: parent.completionDate,
                dueDate: parent.dueDate,
                hasTime: parent.hasTime,
                priority: parent.priority,
                isFlagged: parent.isFlagged,
                isUrgent: parent.isUrgent,
                tags: parent.tags,
                recurrence: parent.recurrence,
                recurrenceDescription: parent.recurrenceDescription,
                externalLinks: parent.externalLinks,
                parentId: parent.parentId,
                subtasks: children,
                creationDate: parent.creationDate,
                lastModifiedDate: parent.lastModifiedDate,
                listOrderIndex: parent.listOrderIndex
            )
        }
    }

    private static func extractExternalLinks(
        attachedUrl: URL?,
        mailUrl: URL?,
        title: String,
        notes: String?
    ) -> [ExternalLink] {
        var links: [ExternalLink] = []
        var seen = Set<String>()

        func append(_ url: URL?, source: ExternalLink.Source) {
            guard let url, seen.insert(url.absoluteString).inserted else { return }
            links.append(ExternalLink(url: url, source: source))
        }

        append(attachedUrl, source: .attached)
        append(mailUrl, source: .mail)
        for url in detectedURLs(in: title) {
            append(url, source: .text)
        }
        if let notes {
            for url in detectedURLs(in: notes) {
                append(url, source: .text)
            }
        }
        return links
    }

    private static func detectedURLs(in text: String) -> [URL] {
        guard !text.isEmpty, let detector = linkDetector else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return detector.matches(in: text, options: [], range: range).compactMap(\.url)
    }

    private static func mapRecurrence(
        from rules: [EKRecurrenceRule]?
    ) -> (ReminderRecurrence, String?) {
        guard let rules, !rules.isEmpty else {
            return (.none, nil)
        }
        let firstRule = rules[0]
        let hasExtraConstraints = firstRule.daysOfTheWeek != nil
            || firstRule.daysOfTheMonth != nil
            || firstRule.daysOfTheYear != nil
            || firstRule.weeksOfTheYear != nil
            || firstRule.monthsOfTheYear != nil
            || firstRule.setPositions != nil

        if rules.count == 1 && firstRule.interval == 1 && !hasExtraConstraints {
            switch firstRule.frequency {
            case .daily: return (.daily, nil)
            case .weekly: return (.weekly, nil)
            case .monthly: return (.monthly, nil)
            case .yearly: return (.yearly, nil)
            @unknown default: return (.custom, "Custom")
            }
        }

        return (.custom, describeRecurrenceRule(firstRule))
    }

    private static func describeRecurrenceRule(_ rule: EKRecurrenceRule) -> String {
        let interval = rule.interval
        switch rule.frequency {
        case .daily:
            return interval == 1 ? "Daily" : "Every \(interval) days"
        case .weekly:
            return interval == 1 ? "Weekly" : "Every \(interval) weeks"
        case .monthly:
            return interval == 1 ? "Monthly" : "Every \(interval) months"
        case .yearly:
            return interval == 1 ? "Yearly" : "Every \(interval) years"
        @unknown default:
            return "Custom"
        }
    }

    private static func applyPublicFields(
        from draft: ReminderDraft,
        to reminder: EKReminder,
        isNew: Bool
    ) {
        let trimmed = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            reminder.title = trimmed
        }
        reminder.notes = draft.notes

        let existingDate = reminder.dueDateComponents?.date
        let existingHasTime = reminder.dueDateComponents?.hour != nil
        let dateChanged = isNew
            || (draft.dueDate != existingDate)
            || (draft.hasTime != existingHasTime)
        if dateChanged {
            replaceDueDateAndAlarms(on: reminder, date: draft.dueDate, hasTime: draft.hasTime)
        }

        let (currentRecurrence, _) = mapRecurrence(from: reminder.recurrenceRules)
        if isNew || draft.recurrence != currentRecurrence {
            applyRecurrence(draft.recurrence, to: reminder)
        }

        reminder.priority = draft.priority.rawValue
    }

    private static func replaceDueDateAndAlarms(
        on reminder: EKReminder,
        date: Date?,
        hasTime: Bool
    ) {
        reminder.dueDateComponents = nil
        reminder.alarms?.forEach { reminder.removeAlarm($0) }

        guard let date else { return }
        var components: Set<Calendar.Component> = [.calendar, .era, .year, .month, .day]
        if hasTime {
            components.formUnion([.timeZone, .hour, .minute, .second])
        }
        let dueComponents = Calendar.current.dateComponents(components, from: date)
        reminder.dueDateComponents = dueComponents

        if hasTime, let resolvedDate = dueComponents.date {
            reminder.addAlarm(EKAlarm(absoluteDate: resolvedDate))
        }
    }

    private static func applyRecurrence(_ recurrence: ReminderRecurrence, to reminder: EKReminder) {
        switch recurrence {
        case .custom:
            // Preserve existing custom EventKit recurrence rules untouched.
            return
        case .none:
            reminder.recurrenceRules?.forEach { reminder.removeRecurrenceRule($0) }
        case .daily:
            reminder.recurrenceRules?.forEach { reminder.removeRecurrenceRule($0) }
            reminder.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil))
        case .weekly:
            reminder.recurrenceRules?.forEach { reminder.removeRecurrenceRule($0) }
            reminder.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil))
        case .monthly:
            reminder.recurrenceRules?.forEach { reminder.removeRecurrenceRule($0) }
            reminder.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: nil))
        case .yearly:
            reminder.recurrenceRules?.forEach { reminder.removeRecurrenceRule($0) }
            reminder.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .yearly, interval: 1, end: nil))
        }
    }
}
