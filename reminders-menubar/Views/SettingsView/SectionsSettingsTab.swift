import SwiftUI

struct SectionsSettingsTab: View {
    @ObservedObject var userPreferences = UserPreferences.shared

    var body: some View {
        Form {
            SettingsSection("Upcoming:") {
                Picker(String(""), selection: $userPreferences.upcomingRemindersInterval) {
                    ForEach(ReminderInterval.allCases, id: \.self) { interval in
                        Text(interval.filterOption).tag(interval)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()

                Toggle(
                    "Show upcoming reminders section",
                    isOn: $userPreferences.showUpcomingReminders
                )

                Toggle(
                    "Hide upcoming reminders in other lists",
                    isOn: $userPreferences.hideUpcomingRemindersFromLists
                )

                Toggle(
                    "Show calendar list name for upcoming reminders",
                    isOn: $userPreferences.showUpcomingReminderListName
                )

                Toggle(isOn: $userPreferences.filterUpcomingRemindersByCalendar) {
                    HStack {
                        Text("Filter by selected calendar lists")
                        Image(rmbSymbol: .filterCircle)
                    }
                }
            }

            SettingsDivider()

            SettingsSection("Tag lists:") {
                Toggle(
                    "Show tag lists before calendar lists",
                    isOn: $userPreferences.showTagsBeforeCalendars
                )

                Toggle(isOn: $userPreferences.filterTagRemindersByCalendar) {
                    HStack {
                        Text("Filter by selected calendar lists")
                        Image(rmbSymbol: .filterCircle)
                    }
                }
            }

            SettingsDivider()

            SettingsSection("Sorting:") {
                Picker(String(""), selection: $userPreferences.reminderSortingOrder) {
                    ForEach(RmbSortingOrder.allCases, id: \.self) { sortingOrder in
                        Text(sortingOrder.title).tag(sortingOrder)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()

                Text(userPreferences.reminderSortingOrder.note)
                    .modifier(SettingsNoteStyle())

                Toggle(
                    "Show reminders with due date on top",
                    isOn: $userPreferences.showRemindersWithDueDateOnTop
                )

                Text("When enabled, reminders with a due date are always shown first, sorted by date. Other sorting options apply only to undated reminders.")
                    .modifier(SettingsNoteStyle())
                    .padding(.leading, 20)

                Toggle(
                    "Show flagged and higher priority first",
                    isOn: $userPreferences.sortRemindersByFlagAndPriority
                )
            }
        }
        .padding(20)
    }
}

#Preview {
    SectionsSettingsTab()
}
