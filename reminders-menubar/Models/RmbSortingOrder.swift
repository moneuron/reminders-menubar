enum RmbSortingOrder: String, Codable, CaseIterable {
    case defaultOrder
    case newestFirst
    case oldestFirst

    var title: String {
        switch self {
        case .defaultOrder:
            return "Default"
        case .newestFirst:
            return "Newest first"
        case .oldestFirst:
            return "Oldest first"
        }
    }

    var note: String {
        switch self {
        case .defaultOrder:
            return "Matches the order displayed in Apple Reminders."
        case .newestFirst:
            return "Sorts reminders by creation or completion date, most recent first."
        case .oldestFirst:
            return "Sorts reminders by creation or completion date, oldest first."
        }
    }
}
