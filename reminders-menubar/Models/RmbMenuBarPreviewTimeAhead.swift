import Foundation

enum RmbMenuBarPreviewTimeAhead: String, Codable, CaseIterable {
    case atTime
    case oneMinute
    case fiveMinutes
    case tenMinutes
    case fifteenMinutes
    case thirtyMinutes
    case oneHour

    var timeInterval: TimeInterval {
        switch self {
        case .atTime:
            return 0
        case .oneMinute:
            return 1 * 60
        case .fiveMinutes:
            return 5 * 60
        case .tenMinutes:
            return 10 * 60
        case .fifteenMinutes:
            return 15 * 60
        case .thirtyMinutes:
            return 30 * 60
        case .oneHour:
            return 60 * 60
        }
    }

    var title: String {
        switch self {
        case .atTime:
            return "When due"
        case .oneMinute:
            return "1 minute"
        case .fiveMinutes:
            return "5 minutes"
        case .tenMinutes:
            return "10 minutes"
        case .fifteenMinutes:
            return "15 minutes"
        case .thirtyMinutes:
            return "30 minutes"
        case .oneHour:
            return "1 hour"
        }
    }
}
