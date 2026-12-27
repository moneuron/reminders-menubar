enum RmbMenuBarCounterType: String, Codable, CaseIterable {
    case due
    case today
    case allReminders
    case disabled
    
    var title: String {
        switch self {
        case .due:
            return "Show due count"
        case .today:
            return "Show today's count"
        case .allReminders:
            return "Show all reminders count"
        case .disabled:
            return "Don't show count"
        }
    }
}
