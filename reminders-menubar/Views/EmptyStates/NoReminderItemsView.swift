import SwiftUI
import EventKit

struct NoReminderItemsView: View {
    enum EmptyListType {
        case allItemsCompleted
        case noUpcomingReminders
        case noRecentReminders
        case noSearchQuery
        case noSearchResults
        
        var message: String {
            switch self {
            case .allItemsCompleted:
                return "All items completed"
            case .noUpcomingReminders:
                return "No upcoming reminders"
            case .noRecentReminders:
                return "No recent reminders"
            case .noSearchQuery:
                return "Type to search reminders"
            case .noSearchResults:
                return "No results found"
            }
        }
    }
    
    var emptyList: EmptyListType
    
    var body: some View {
        HStack(alignment: .center) {
            Image(rmbSymbol: .tray)
            Text(emptyList.message)
        }
        .font(.callout)
        .padding(.leading, 0.5)
        .padding(.bottom, 4)
    }
}

#Preview {
    NoReminderItemsView(emptyList: .allItemsCompleted)
    NoReminderItemsView(emptyList: .noUpcomingReminders)
    NoReminderItemsView(emptyList: .noRecentReminders)
}
