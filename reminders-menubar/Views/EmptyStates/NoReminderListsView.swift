import SwiftUI

struct NoReminderListsView: View {
    private let appleRemindersUrl = URL(string: "x-apple-reminderkit://")

    var body: some View {
        VStack(spacing: 4) {
            Image(rmbSymbol: .calendarBadgeExclamationmark)
                .font(.title)

            Text("No reminder lists found")
                .font(.headline)
                .multilineTextAlignment(.center)

            Text("Create a list in Apple Reminders to get started")
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            if let appleRemindersUrl {
                Button("Open Apple Reminders") {
                    NSWorkspace.shared.open(appleRemindersUrl)
                }
                .padding(.top, 6)
            }
        }
        .padding(.bottom, 36)
        .padding(.horizontal, 12)
    }
}

#Preview {
    NoReminderListsView()
}
