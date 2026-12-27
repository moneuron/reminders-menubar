import Foundation

public struct ReminderDraft: Equatable, Sendable {
    public var title: String
    public var notes: String?
    public var calendarId: String
    public var dueDate: Date?
    public var hasTime: Bool
    public var priority: ReminderPriority
    public var isFlagged: Bool
    public var isUrgent: Bool
    public var tags: [ReminderTag]
    public var recurrence: ReminderRecurrence

    public init(
        title: String,
        notes: String? = nil,
        calendarId: String,
        dueDate: Date? = nil,
        hasTime: Bool = false,
        priority: ReminderPriority = .none,
        isFlagged: Bool = false,
        isUrgent: Bool = false,
        tags: [ReminderTag] = [],
        recurrence: ReminderRecurrence = .none
    ) {
        self.title = title
        self.notes = notes
        self.calendarId = calendarId
        self.dueDate = dueDate
        self.hasTime = hasTime
        self.priority = priority
        self.isFlagged = isFlagged
        self.isUrgent = isUrgent
        self.tags = tags
        self.recurrence = recurrence
    }

    public init(from snapshot: ReminderSnapshot) {
        self.title = snapshot.title
        self.notes = snapshot.notes
        self.calendarId = snapshot.calendarId
        self.dueDate = snapshot.dueDate
        self.hasTime = snapshot.hasTime
        self.priority = snapshot.priority
        self.isFlagged = snapshot.isFlagged
        self.isUrgent = snapshot.isUrgent
        self.tags = snapshot.tags
        self.recurrence = snapshot.recurrence
    }
}
