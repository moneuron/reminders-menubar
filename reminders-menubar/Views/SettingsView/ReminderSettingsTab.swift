import SwiftUI

struct ReminderSettingsTab: View {
    @ObservedObject var userPreferences = UserPreferences.shared

    var body: some View {
        Form {
            SettingsSection("New reminder:") {
                Toggle(
                    "Auto suggest today as date",
                    isOn: $userPreferences.autoSuggestToday
                )

                Toggle(
                    "Close window after creating a reminder",
                    isOn: $userPreferences.closePopoverAfterCreatingReminder
                )

                Text("Useful for quickly creating a reminder without further interaction. After saving, reopen the window to view, edit, or add reminders.")
                    .modifier(SettingsNoteStyle())
                    .padding(.leading, 20)
            }

            SettingsDivider()

            SettingsSection("Reminder display:") {
                Toggle(
                    "Show notes below each reminder",
                    isOn: $userPreferences.showNotesInReminderItem
                )

                Text("Note previews are limited to two lines.")
                    .modifier(SettingsNoteStyle())
                    .padding(.leading, 20)

                Toggle(
                    "Show external links below each reminder",
                    isOn: $userPreferences.showExternalLinksInReminderItem
                )

                Text("Includes attached links, Mail links, and links found in titles or notes.")
                    .modifier(SettingsNoteStyle())
                    .padding(.leading, 20)
            }

            SettingsDivider()

            SettingsSection("Completion:") {
                Toggle(
                    "Show animation before completing reminders",
                    isOn: $userPreferences.completionAnimationEnabled
                )

                Text("When disabled, reminders are completed instantly without animation.")
                    .modifier(SettingsNoteStyle())
                    .padding(.leading, 20)
            }
        }
        .padding(20)
    }
}

#Preview {
    ReminderSettingsTab()
}
