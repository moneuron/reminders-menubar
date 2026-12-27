import Foundation

public struct ReminderSnapshot: Identifiable, Hashable, Sendable {
    public let id: String
    public let calendarId: String
    public let title: String
    public let notes: String?
    public let isCompleted: Bool
    public let completionDate: Date?
    public let dueDate: Date?
    public let hasTime: Bool
    public let priority: ReminderPriority
    public let isFlagged: Bool
    public let isUrgent: Bool
    public let tags: [ReminderTag]
    public let recurrence: ReminderRecurrence
    public let recurrenceDescription: String?
    public let externalLinks: [ExternalLink]
    public let parentId: String?
    public let subtasks: [ReminderSnapshot]
    public let creationDate: Date?
    public let lastModifiedDate: Date?
    public let listOrderIndex: Int?

    public init(
        id: String,
        calendarId: String,
        title: String,
        notes: String? = nil,
        isCompleted: Bool = false,
        completionDate: Date? = nil,
        dueDate: Date? = nil,
        hasTime: Bool = false,
        priority: ReminderPriority = .none,
        isFlagged: Bool = false,
        isUrgent: Bool = false,
        tags: [ReminderTag] = [],
        recurrence: ReminderRecurrence = .none,
        recurrenceDescription: String? = nil,
        externalLinks: [ExternalLink] = [],
        parentId: String? = nil,
        subtasks: [ReminderSnapshot] = [],
        creationDate: Date? = nil,
        lastModifiedDate: Date? = nil,
        listOrderIndex: Int? = nil
    ) {
        self.id = id
        self.calendarId = calendarId
        self.title = title
        self.notes = notes
        self.isCompleted = isCompleted
        self.completionDate = completionDate
        self.dueDate = dueDate
        self.hasTime = hasTime
        self.priority = priority
        self.isFlagged = isFlagged
        self.isUrgent = isUrgent
        self.tags = tags
        self.recurrence = recurrence
        self.recurrenceDescription = recurrenceDescription
        self.externalLinks = externalLinks
        self.parentId = parentId
        self.subtasks = subtasks
        self.creationDate = creationDate
        self.lastModifiedDate = lastModifiedDate
        self.listOrderIndex = listOrderIndex
    }

    public var hasDueDate: Bool { dueDate != nil }
    public var isAnytime: Bool { dueDate == nil }

    public func isOverdue(now: Date, calendar: Calendar = .current) -> Bool {
        guard let dueDate else { return false }
        if hasTime {
            return dueDate < now
        }
        return calendar.startOfDay(for: dueDate) < calendar.startOfDay(for: now)
    }

    public func isDueToday(now: Date, calendar: Calendar = .current) -> Bool {
        guard let dueDate else { return false }
        return calendar.isDate(dueDate, inSameDayAs: now)
    }

    public func isDueTodayOrOverdue(now: Date, calendar: Calendar = .current) -> Bool {
        guard let dueDate else { return false }
        return calendar.startOfDay(for: dueDate) <= calendar.startOfDay(for: now)
    }

    public func isUpcoming(now: Date, calendar: Calendar = .current) -> Bool {
        guard let dueDate else { return false }
        return calendar.startOfDay(for: dueDate) > calendar.startOfDay(for: now)
    }
}
