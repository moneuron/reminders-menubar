import Foundation

public protocol RemindersRepositoryProtocol: Sendable {
    var authorizationStatus: RemindersAuthorizationStatus { get }
    func requestAccess() async throws -> Bool
    func fetchSnapshot(includeCompleted: Bool) async throws -> RemindersFetchSnapshot
    func createReminder(_ draft: ReminderDraft) async throws -> String
    func updateReminder(id: String, draft: ReminderDraft) async throws
    func setCompleted(_ isCompleted: Bool, reminderId: String, includeSubtasks: Bool) async throws
    func deleteReminder(id: String) async throws
    func moveReminder(id: String, toCalendarId: String) async throws
    func setDueDate(_ date: Date?, hasTime: Bool, reminderId: String) async throws
    func setPriority(_ priority: ReminderPriority, reminderId: String) async throws
    func setFlagged(_ isFlagged: Bool, reminderId: String) async throws
    func setUrgent(_ isUrgent: Bool, reminderId: String) async throws
    func setTags(_ tags: [ReminderTag], reminderId: String) async throws
    func setRecurrence(_ recurrence: ReminderRecurrence, reminderId: String) async throws
    func externalChangesStream() -> AsyncStream<Void>
}
