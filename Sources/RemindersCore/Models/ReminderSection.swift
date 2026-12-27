import Foundation

public enum GroupingMode: String, CaseIterable, Hashable, Codable, Sendable {
    case schedule
    case list
}

public enum ReminderSectionKind: Hashable, Sendable {
    case today
    case upcoming
    case anytime
    case completed
    case list(ListDescriptor)
}

public struct ReminderSection: Identifiable, Hashable, Sendable {
    public let id: String
    public let kind: ReminderSectionKind
    public let title: String
    public let list: ListDescriptor?
    public let reminders: [ReminderSnapshot]

    public init(
        id: String,
        kind: ReminderSectionKind,
        title: String,
        list: ListDescriptor? = nil,
        reminders: [ReminderSnapshot]
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.list = list
        self.reminders = reminders
    }
}

public struct ReminderFilter: Hashable, Sendable {
    /// `nil` represents "all lists selected", avoiding accidental empty-filter wipes on first launch.
    public var selectedListIds: Set<String>?
    public var selectedTags: Set<ReminderTag>
    public var showCompleted: Bool
    public var groupingMode: GroupingMode

    public init(
        selectedListIds: Set<String>? = nil,
        selectedTags: Set<ReminderTag> = [],
        showCompleted: Bool = false,
        groupingMode: GroupingMode = .schedule
    ) {
        self.selectedListIds = selectedListIds
        self.selectedTags = selectedTags
        self.showCompleted = showCompleted
        self.groupingMode = groupingMode
    }
}

public struct RemindersFetchSnapshot: Equatable, Sendable {
    public let lists: [ListDescriptor]
    public let reminders: [ReminderSnapshot]
    public let availableTags: [ReminderTag]

    public init(
        lists: [ListDescriptor],
        reminders: [ReminderSnapshot],
        availableTags: [ReminderTag]
    ) {
        self.lists = lists
        self.reminders = reminders
        self.availableTags = availableTags
    }
}
