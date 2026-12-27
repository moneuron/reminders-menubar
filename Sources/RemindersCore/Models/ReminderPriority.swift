import Foundation

public enum ReminderPriority: Int, CaseIterable, Hashable, Comparable, Codable, Sendable {
    case none = 0
    case high = 1
    case medium = 5
    case low = 9

    /// Higher rank sorts earlier when prioritizing important reminders.
    public var sortRank: Int {
        switch self {
        case .high: 3
        case .medium: 2
        case .low: 1
        case .none: 0
        }
    }

    public var displayTitle: String {
        switch self {
        case .none: "None"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }

    public static func < (lhs: ReminderPriority, rhs: ReminderPriority) -> Bool {
        lhs.sortRank < rhs.sortRank
    }

    /// Maps raw EventKit integer priorities (0 = none, 1...4 = high, 5 = medium, 6...9 = low).
    public static func fromEventKitRawValue(_ rawValue: Int) -> ReminderPriority {
        switch rawValue {
        case 1...4: .high
        case 5: .medium
        case 6...9: .low
        default: .none
        }
    }
}
