import Foundation

enum ReminderInterval: String, Codable, CaseIterable {
    case due
    case today
    case week
    case month
    case all

    var sectionTitle: String {
        switch self {
        case .due:
            return "Due"
        case .today:
            return "Today"
        case .week:
            return "In a Week"
        case .month:
            return "In a Month"
        case .all:
            return "Scheduled"
        }
    }

    var filterOption: String {
        switch self {
        case .due:
            return "Due"
        case .today:
            return "Today"
        case .week:
            return "In a Week"
        case .month:
            return "In a Month"
        case .all:
            return "All"
        }
    }

    var endingDate: Date? {
        switch self {
        case .due:
            return Date()
        case .today:
            return Calendar.current.endOfDay(for: Date())
        case .week:
            return Calendar.current.date(byAdding: .weekOfMonth, value: 1, to: Date())
        case .month:
            return Calendar.current.date(byAdding: .month, value: 1, to: Date())
        case .all:
            return .distantFuture
        }
    }
}
