import Foundation

public enum RmbIcon: String, CaseIterable, Codable, Identifiable, Sendable {
    case minimalLogo = "icon-default"
    case note1 = "icon-note-1"
    case note2 = "icon-note-2"
    case note3 = "icon-note-3"
    case note4 = "icon-note-4"
    case note5 = "icon-note-5"
    case bell1 = "icon-bell-1"
    case bell2 = "icon-bell-2"
    case reminder1 = "icon-reminder-1"
    case reminder2 = "icon-reminder-2"
    case reminder3 = "icon-reminder-3"
    case sfsymbols1 = "checklist"
    case sfsymbols2 = "circle.inset.filled"
    case smalldot = "icon-small-dot"

    public static let defaultIcon: RmbIcon = .minimalLogo

    public var id: String { rawValue }

    public var isSFSymbol: Bool {
        switch self {
        case .sfsymbols1, .sfsymbols2:
            return true
        default:
            return false
        }
    }

    public var displayName: String {
        switch self {
        case .minimalLogo: "Default"
        case .note1: "Note 1"
        case .note2: "Note 2"
        case .note3: "Note 3"
        case .note4: "Note 4"
        case .note5: "Note 5"
        case .bell1: "Bell 1"
        case .bell2: "Bell 2"
        case .reminder1: "Reminder 1"
        case .reminder2: "Reminder 2"
        case .reminder3: "Reminder 3"
        case .sfsymbols1: "Checklist"
        case .sfsymbols2: "Circle"
        case .smalldot: "Small Dot"
        }
    }
}

public enum RmbColorScheme: String, CaseIterable, Codable, Sendable {
    case system
    case light
    case dark

    public var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

public enum RmbSortingOrder: String, CaseIterable, Codable, Sendable {
    case defaultOrder
    case newestFirst
    case oldestFirst

    public var title: String {
        switch self {
        case .defaultOrder: "Default"
        case .newestFirst: "Newest first"
        case .oldestFirst: "Oldest first"
        }
    }

    public var note: String {
        switch self {
        case .defaultOrder:
            return "Matches the manual order in Apple Reminders."
        case .newestFirst:
            return "Most recently created reminders appear first."
        case .oldestFirst:
            return "Oldest reminders appear first."
        }
    }
}

public enum RmbMenuBarCounterType: String, CaseIterable, Codable, Sendable {
    case due
    case today
    case allReminders
    case disabled

    public var title: String {
        switch self {
        case .due: "Due"
        case .today: "Today"
        case .allReminders: "All reminders"
        case .disabled: "No count"
        }
    }
}

public enum RmbMenuBarPreviewTimeAhead: String, CaseIterable, Codable, Sendable {
    case atTime
    case oneMinute
    case fiveMinutes
    case tenMinutes
    case fifteenMinutes
    case thirtyMinutes
    case oneHour

    public var timeInterval: TimeInterval {
        switch self {
        case .atTime: 0
        case .oneMinute: 60
        case .fiveMinutes: 5 * 60
        case .tenMinutes: 10 * 60
        case .fifteenMinutes: 15 * 60
        case .thirtyMinutes: 30 * 60
        case .oneHour: 60 * 60
        }
    }

    public var title: String {
        switch self {
        case .atTime: "At time"
        case .oneMinute: "1 minute before"
        case .fiveMinutes: "5 minutes before"
        case .tenMinutes: "10 minutes before"
        case .fifteenMinutes: "15 minutes before"
        case .thirtyMinutes: "30 minutes before"
        case .oneHour: "1 hour before"
        }
    }
}

public enum CopyProperty: String, CaseIterable, Codable, Sendable {
    case title
    case notes
    case date
    case url
    case tags
    case priority
    case list

    public static var defaultOptions: [CopyPropertyOption] {
        let enabledByDefault: Set<CopyProperty> = [.title, .notes, .date, .url]
        return allCases.map {
            CopyPropertyOption(property: $0, isEnabled: enabledByDefault.contains($0))
        }
    }

    public static func reconciledOptions(from saved: [CopyPropertyOption]) -> [CopyPropertyOption] {
        let savedProperties = Set(saved.map(\.property))
        let validOptions = saved.filter { allCases.contains($0.property) }
        let newOptions = allCases
            .filter { !savedProperties.contains($0) }
            .map { CopyPropertyOption(property: $0, isEnabled: false) }
        return validOptions + newOptions
    }

    public var displayName: String {
        switch self {
        case .title: "Title"
        case .notes: "Notes"
        case .date: "Date"
        case .url: "URL"
        case .tags: "Tags"
        case .priority: "Priority"
        case .list: "List"
        }
    }
}

public struct CopyPropertyOption: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String { property.rawValue }
    public let property: CopyProperty
    public var isEnabled: Bool

    public init(property: CopyProperty, isEnabled: Bool) {
        self.property = property
        self.isEnabled = isEnabled
    }
}
