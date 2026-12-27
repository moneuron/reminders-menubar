import Foundation
import RemindersCore

actor FakeRemindersRepository: RemindersRepositoryProtocol {
    private var _authorizationStatus: RemindersAuthorizationStatus
    private var snapshot: RemindersFetchSnapshot
    private var fetchDelayNanoseconds: UInt64 = 0
    private var failNextFetch: Error?
    private var failNextMutation: Error?
    private var changeContinuation: AsyncStream<Void>.Continuation?

    private(set) var fetchCallCount: Int = 0
    private(set) var lastIncludeCompleted: Bool?
    private(set) var createdDrafts: [ReminderDraft] = []
    private(set) var updatedItems: [(id: String, draft: ReminderDraft)] = []
    private(set) var completedCalls: [(id: String, isCompleted: Bool, includeSubtasks: Bool)] = []
    private(set) var deletedIds: [String] = []
    private(set) var movedCalls: [(id: String, toCalendarId: String)] = []

    // Synchronized mirror so nonisolated `authorizationStatus` works safely under Swift 6.
    private let authLock = NSLock()
    private nonisolated(unsafe) var mirroredAuthStatus: RemindersAuthorizationStatus

    init(
        authorizationStatus: RemindersAuthorizationStatus = .authorized,
        lists: [ListDescriptor] = [],
        reminders: [ReminderSnapshot] = [],
        availableTags: [ReminderTag] = []
    ) {
        self._authorizationStatus = authorizationStatus
        self.mirroredAuthStatus = authorizationStatus
        self.snapshot = RemindersFetchSnapshot(
            lists: lists,
            reminders: reminders,
            availableTags: availableTags
        )
    }

    nonisolated var authorizationStatus: RemindersAuthorizationStatus {
        authLock.lock()
        defer { authLock.unlock() }
        return mirroredAuthStatus
    }

    func setAuthorizationStatus(_ status: RemindersAuthorizationStatus) {
        _authorizationStatus = status
        authLock.lock()
        mirroredAuthStatus = status
        authLock.unlock()
    }

    func setSnapshot(_ newSnapshot: RemindersFetchSnapshot) {
        snapshot = newSnapshot
    }

    func setFetchDelay(nanoseconds: UInt64) {
        fetchDelayNanoseconds = nanoseconds
    }

    func setFailNextFetch(_ error: Error?) {
        failNextFetch = error
    }

    func setFailNextMutation(_ error: Error?) {
        failNextMutation = error
    }

    func emitExternalChange() {
        changeContinuation?.yield(())
    }

    func requestAccess() async throws -> Bool {
        let granted = _authorizationStatus == .authorized
        return granted
    }

    func fetchSnapshot(includeCompleted: Bool) async throws -> RemindersFetchSnapshot {
        fetchCallCount += 1
        lastIncludeCompleted = includeCompleted

        if fetchDelayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: fetchDelayNanoseconds)
        }
        if let error = failNextFetch {
            failNextFetch = nil
            throw error
        }
        guard _authorizationStatus == .authorized else {
            throw AppError.notAuthorized
        }
        return snapshot
    }

    func createReminder(_ draft: ReminderDraft) async throws -> String {
        if let error = failNextMutation {
            failNextMutation = nil
            throw error
        }
        createdDrafts.append(draft)
        let id = "created-\(createdDrafts.count)"
        let item = ReminderSnapshot(
            id: id,
            calendarId: draft.calendarId,
            title: draft.title,
            notes: draft.notes,
            dueDate: draft.dueDate,
            hasTime: draft.hasTime,
            priority: draft.priority,
            isFlagged: draft.isFlagged,
            isUrgent: draft.isUrgent,
            tags: draft.tags,
            recurrence: draft.recurrence
        )
        snapshot = RemindersFetchSnapshot(
            lists: snapshot.lists,
            reminders: snapshot.reminders + [item],
            availableTags: Set(snapshot.availableTags + draft.tags).sorted()
        )
        return id
    }

    func updateReminder(id: String, draft: ReminderDraft) async throws {
        if let error = failNextMutation {
            failNextMutation = nil
            throw error
        }
        updatedItems.append((id: id, draft: draft))
    }

    func setCompleted(_ isCompleted: Bool, reminderId: String, includeSubtasks: Bool) async throws {
        if let error = failNextMutation {
            failNextMutation = nil
            throw error
        }
        completedCalls.append((id: reminderId, isCompleted: isCompleted, includeSubtasks: includeSubtasks))
        snapshot = RemindersFetchSnapshot(
            lists: snapshot.lists,
            reminders: updateCompletion(
                in: snapshot.reminders,
                targetId: reminderId,
                isCompleted: isCompleted,
                includeSubtasks: includeSubtasks
            ),
            availableTags: snapshot.availableTags
        )
    }

    private func updateCompletion(
        in items: [ReminderSnapshot],
        targetId: String,
        isCompleted: Bool,
        includeSubtasks: Bool
    ) -> [ReminderSnapshot] {
        items.map { item in
            if item.id == targetId {
                let updatedSubs = includeSubtasks
                    ? item.subtasks.map { sub in
                        ReminderSnapshot(
                            id: sub.id,
                            calendarId: sub.calendarId,
                            title: sub.title,
                            notes: sub.notes,
                            isCompleted: isCompleted,
                            dueDate: sub.dueDate,
                            hasTime: sub.hasTime,
                            priority: sub.priority,
                            isFlagged: sub.isFlagged,
                            isUrgent: sub.isUrgent,
                            tags: sub.tags,
                            recurrence: sub.recurrence,
                            parentId: sub.parentId
                        )
                    }
                    : item.subtasks
                return ReminderSnapshot(
                    id: item.id,
                    calendarId: item.calendarId,
                    title: item.title,
                    notes: item.notes,
                    isCompleted: isCompleted,
                    dueDate: item.dueDate,
                    hasTime: item.hasTime,
                    priority: item.priority,
                    isFlagged: item.isFlagged,
                    isUrgent: item.isUrgent,
                    tags: item.tags,
                    recurrence: item.recurrence,
                    parentId: item.parentId,
                    subtasks: updatedSubs
                )
            }
            guard !item.subtasks.isEmpty else { return item }
            let updatedSubs = updateCompletion(
                in: item.subtasks,
                targetId: targetId,
                isCompleted: isCompleted,
                includeSubtasks: includeSubtasks
            )
            return ReminderSnapshot(
                id: item.id,
                calendarId: item.calendarId,
                title: item.title,
                notes: item.notes,
                isCompleted: item.isCompleted,
                dueDate: item.dueDate,
                hasTime: item.hasTime,
                priority: item.priority,
                isFlagged: item.isFlagged,
                isUrgent: item.isUrgent,
                tags: item.tags,
                recurrence: item.recurrence,
                parentId: item.parentId,
                subtasks: updatedSubs
            )
        }
    }

    func deleteReminder(id: String) async throws {
        if let error = failNextMutation {
            failNextMutation = nil
            throw error
        }
        deletedIds.append(id)
        snapshot = RemindersFetchSnapshot(
            lists: snapshot.lists,
            reminders: snapshot.reminders.compactMap { item in
                if item.id == id { return nil }
                return ReminderSnapshot(
                    id: item.id,
                    calendarId: item.calendarId,
                    title: item.title,
                    subtasks: item.subtasks.filter { $0.id != id }
                )
            },
            availableTags: snapshot.availableTags
        )
    }

    func moveReminder(id: String, toCalendarId: String) async throws {
        if let error = failNextMutation {
            failNextMutation = nil
            throw error
        }
        movedCalls.append((id: id, toCalendarId: toCalendarId))
    }

    func setDueDate(_ date: Date?, hasTime: Bool, reminderId: String) async throws {
        if let error = failNextMutation { failNextMutation = nil; throw error }
    }

    func setPriority(_ priority: ReminderPriority, reminderId: String) async throws {
        if let error = failNextMutation { failNextMutation = nil; throw error }
    }

    func setFlagged(_ isFlagged: Bool, reminderId: String) async throws {
        if let error = failNextMutation { failNextMutation = nil; throw error }
    }

    func setUrgent(_ isUrgent: Bool, reminderId: String) async throws {
        if let error = failNextMutation { failNextMutation = nil; throw error }
    }

    func setTags(_ tags: [ReminderTag], reminderId: String) async throws {
        if let error = failNextMutation { failNextMutation = nil; throw error }
    }

    func setRecurrence(_ recurrence: ReminderRecurrence, reminderId: String) async throws {
        if let error = failNextMutation { failNextMutation = nil; throw error }
    }

    nonisolated func externalChangesStream() -> AsyncStream<Void> {
        AsyncStream { continuation in
            Task { await self.storeContinuation(continuation) }
        }
    }

    private func storeContinuation(_ continuation: AsyncStream<Void>.Continuation) {
        self.changeContinuation = continuation
    }
}
