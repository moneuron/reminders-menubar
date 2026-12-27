import Foundation

@MainActor
public protocol RemindersStoreProtocol: AnyObject {
    var authorizationStatus: RemindersAuthorizationStatus { get }
    var isLoading: Bool { get }
    var lists: [ListDescriptor] { get }
    var allReminders: [ReminderSnapshot] { get }
    var sections: [ReminderSection] { get }
    var availableTags: [ReminderTag] { get }
    var filter: ReminderFilter { get }
    var defaultListId: String? { get }
    var menuBarPresentation: MenuBarPresentation { get }
    var lastError: AppError? { get }
    var pendingCompletionUndo: CompletionUndoRecord? { get }

    func list(for id: String) -> ListDescriptor?

    func start()
    func stop()
    func requestAuthorization() async
    func reload() async
    func createReminder(_ draft: ReminderDraft) async
    func updateReminder(id: String, draft: ReminderDraft) async
    func toggleComplete(reminderId: String, includeSubtasks: Bool) async
    func undoLastCompletion() async
    func dismissCompletionUndo()
    func deleteReminder(id: String) async
    func moveReminder(id: String, toListId: String) async
    func setDueDate(_ date: Date?, hasTime: Bool, reminderId: String) async
    func setPriority(_ priority: ReminderPriority, reminderId: String) async
    func setFlagged(_ isFlagged: Bool, reminderId: String) async
    func setUrgent(_ isUrgent: Bool, reminderId: String) async
    func setTags(_ tags: [ReminderTag], reminderId: String) async
    func setRecurrence(_ recurrence: ReminderRecurrence, reminderId: String) async
    func toggleListFilter(listId: String)
    func selectAllLists()
    func toggleTagFilter(_ tag: ReminderTag)
    func clearTagFilters()
    func setShowCompleted(_ show: Bool)
    func setGroupingMode(_ mode: GroupingMode)
    func setDefaultListId(_ id: String?)
    func formattedCopyText(for reminderId: String) -> String?
    func dismissError()
}
