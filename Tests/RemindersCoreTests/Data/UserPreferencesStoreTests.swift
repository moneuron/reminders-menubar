import Foundation
import RemindersCore
import Testing

@Suite("UserPreferencesStore")
struct UserPreferencesStoreTests {
    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "com.remindersmenubar.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    @Test("Preserves all legacy UserDefaults keys, mismatched names, JSON encodings, and saved icons")
    @MainActor
    func legacyKeyBackwardCompatibility() throws {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Pre-populate UserDefaults with exact legacy keys & encodings from existing app versions
        defaults.set("icon-bell-2", forKey: "reminderMenuBarIcon")
        defaults.set(["cal-1", "cal-2"], forKey: "calendarIdentifiersFilter")
        defaults.set("cal-2", forKey: "calendarIdentifierForSaving")
        defaults.set(["work", "urgent"], forKey: "tagsFilter")
        defaults.set(true, forKey: "autoSuggestTodayForNewReminders")
        defaults.set(true, forKey: "closePopoverAfterCreatingReminder")
        defaults.set("dark", forKey: "rmbColorScheme")
        defaults.set(false, forKey: "backgroundIsTransparent")
        defaults.set(false, forKey: "showRemindersWithDueDateOnTop")
        defaults.set(false, forKey: "sortRemindersByPriority")
        defaults.set(try JSONEncoder().encode(RmbSortingOrder.oldestFirst), forKey: "reminderSortingOrder")
        defaults.set(true, forKey: "showExternalLinksInReminderItem")
        defaults.set(true, forKey: "showNotesInReminderItem")
        defaults.set(false, forKey: "completionAnimationEnabled")
        defaults.set(try JSONEncoder().encode(RmbMenuBarCounterType.due), forKey: "menuBarCounterType")
        defaults.set(true, forKey: "filterMenuBarCountByCalendar")
        defaults.set(true, forKey: "hideMenuBarIconWhenCounterIsShown")
        defaults.set(true, forKey: "menuBarReminderPreviewEnabled")
        defaults.set(
            try JSONEncoder().encode(RmbMenuBarPreviewTimeAhead.thirtyMinutes),
            forKey: "menuBarReminderPreviewTimeAhead"
        )
        defaults.set(24, forKey: "menuBarReminderPreviewMaxLength")
        defaults.set(true, forKey: "hideCounterWhenReminderPreviewIsShown")
        defaults.set(true, forKey: "menuBarReminderPreviewShowTodayReminders")
        let customCopy = [CopyPropertyOption(property: .title, isEnabled: true)]
        defaults.set(try JSONEncoder().encode(customCopy), forKey: "copyProperties")
        defaults.set(true, forKey: "copyIncludePropertyNames")

        var onChangeCount = 0
        let store = UserPreferencesStore(defaults: defaults, reduceTransparency: false)
        store.onChange = { onChangeCount += 1 }

        // Zero spurious initial onChange fires
        #expect(onChangeCount == 0)

        #expect(store.reminderMenuBarIcon == .bell2)
        #expect(store.calendarIdentifiersFilter == ["cal-1", "cal-2"])
        #expect(store.calendarIdentifierForSaving == "cal-2")
        #expect(store.tagsFilter == ["work", "urgent"])
        #expect(store.autoSuggestToday == true)
        #expect(store.closePopoverAfterCreatingReminder == true)
        #expect(store.rmbColorScheme == .dark)
        #expect(store.preferTransparentBackground == false)
        #expect(store.isTransparencyEnabled == false)
        #expect(store.showRemindersWithDueDateOnTop == false)
        #expect(store.sortRemindersByFlagAndPriority == false)
        #expect(store.reminderSortingOrder == .oldestFirst)
        #expect(store.showExternalLinksInReminderItem == true)
        #expect(store.showNotesInReminderItem == true)
        #expect(store.completionAnimationEnabled == false)
        #expect(store.menuBarCounterType == .due)
        #expect(store.filterMenuBarContentByCalendar == true)
        #expect(store.hideMenuBarIconWhenContentIsShown == true)
        #expect(store.menuBarReminderPreviewEnabled == true)
        #expect(store.menuBarReminderPreviewTimeAhead == .thirtyMinutes)
        #expect(store.menuBarReminderPreviewMaxLength == 24)
        #expect(store.hideCounterWhenReminderPreviewIsShown == true)
        #expect(store.menuBarReminderPreviewShowTodayReminders == true)
        #expect(store.copyPropertyOptions.count == CopyProperty.allCases.count)
        #expect(store.copyPropertyOptions.first == CopyPropertyOption(property: .title, isEnabled: true))
        #expect(store.copyIncludePropertyNames == true)

        // Mutating writes back to exact legacy keys and invokes onChange once per real change
        store.reminderSortingOrder = .defaultOrder
        store.reminderSortingOrder = .defaultOrder // identical value should NOT fire onChange
        #expect(onChangeCount == 1)

        let decodedOrder = try JSONDecoder().decode(
            RmbSortingOrder.self,
            from: defaults.data(forKey: "reminderSortingOrder")!
        )
        #expect(decodedOrder == .defaultOrder)
    }

    @Test("Fresh install defaults to minimalLogo icon and preserves all 13 legacy icon rawValues")
    @MainActor
    func defaultIconAndLegacyIcons() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserPreferencesStore(defaults: defaults)
        #expect(store.reminderMenuBarIcon == .minimalLogo)
        #expect(store.reminderMenuBarIcon.rawValue == "icon-default")
        #expect(store.preferTransparentBackground == true)
        #expect(store.showRemindersWithDueDateOnTop == true)
        #expect(store.sortRemindersByFlagAndPriority == true)
        #expect(store.completionAnimationEnabled == true)
        #expect(store.menuBarReminderPreviewMaxLength == 10)
        #expect(store.groupingMode == .schedule)
        #expect(store.showCompletedReminders == false)

        let legacyRawValues = [
            "icon-note-1", "icon-note-2", "icon-note-3", "icon-note-4", "icon-note-5",
            "icon-bell-1", "icon-bell-2",
            "icon-reminder-1", "icon-reminder-2", "icon-reminder-3",
            "checklist", "circle.inset.filled", "icon-small-dot",
        ]
        for raw in legacyRawValues {
            #expect(RmbIcon(rawValue: raw) != nil)
        }
    }
}
