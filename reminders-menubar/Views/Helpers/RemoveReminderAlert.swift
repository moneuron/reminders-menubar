import SwiftUI
import EventKit

@MainActor
func removeReminderAlert(for reminder: EKReminder, onRemove: (() -> Void)? = nil) -> Alert {
    Alert(
        title: Text("Remove reminder?"),
        message: Text("This action will remove '\(reminder.title)' and cannot be undone"),
        primaryButton: .destructive(Text("Remove"), action: {
            MainActor.assumeIsolated {
                RemindersService.shared.remove(reminder: reminder)
                onRemove?()
            }
        }),
        secondaryButton: .cancel(Text("Cancel"))
    )
}
