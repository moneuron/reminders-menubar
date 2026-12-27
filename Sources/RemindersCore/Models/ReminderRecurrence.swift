import Foundation

public enum ReminderRecurrence: String, CaseIterable, Hashable, Codable, Sendable {
    case none
    case daily
    case weekly
    case monthly
    case yearly
    case custom

    public static let standardCases: [ReminderRecurrence] = [
        .none,
        .daily,
        .weekly,
        .monthly,
        .yearly,
    ]

    public var displayTitle: String {
        switch self {
        case .none: "Never"
        case .daily: "Daily"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        case .yearly: "Yearly"
        case .custom: "Custom"
        }
    }
}
