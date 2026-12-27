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

    @Test("Fresh install uses clean streamlined defaults and respects system reduceTransparency")
    @MainActor
    func freshDefaults() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserPreferencesStore(defaults: defaults, reduceTransparency: false)
        #expect(store.menuBarDisplayMode == .iconAndCount)
        #expect(store.calendarIdentifierForSaving == nil)
        #expect(store.calendarIdentifiersFilter == nil)
        #expect(store.tagsFilter == [])
        #expect(store.groupingMode == .schedule)
        #expect(store.showCompletedReminders == false)
        #expect(store.isTransparencyEnabled == true)

        store.reduceTransparency = true
        #expect(store.isTransparencyEnabled == false)
    }

    @Test("Persists streamlined keys and fires onChange only on actual changes")
    @MainActor
    func persistenceAndOnChange() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var onChangeCount = 0
        let store = UserPreferencesStore(defaults: defaults)
        store.onChange = { onChangeCount += 1 }

        #expect(onChangeCount == 0)

        store.menuBarDisplayMode = .nextReminder
        store.menuBarDisplayMode = .nextReminder // duplicate write should not fire onChange
        store.calendarIdentifierForSaving = "cal-work"
        store.calendarIdentifiersFilter = ["cal-1", "cal-2"]
        store.tagsFilter = ["errands", "work"]
        store.groupingMode = .list
        store.showCompletedReminders = true

        #expect(onChangeCount == 6)

        // Reload in a fresh store backed by the same isolated defaults
        let reloaded = UserPreferencesStore(defaults: defaults)
        #expect(reloaded.menuBarDisplayMode == .nextReminder)
        #expect(reloaded.calendarIdentifierForSaving == "cal-work")
        #expect(reloaded.calendarIdentifiersFilter == ["cal-1", "cal-2"])
        #expect(reloaded.tagsFilter == ["errands", "work"])
        #expect(reloaded.groupingMode == .list)
        #expect(reloaded.showCompletedReminders == true)
    }

    @Test("Migrates legacy menuBarCounterType and menuBarReminderPreviewEnabled into MenuBarDisplayMode")
    @MainActor
    func legacyMenuBarMigration() throws {
        // 1. Legacy preview enabled -> .nextReminder
        do {
            let (defaults, suiteName) = makeIsolatedDefaults()
            defer { defaults.removePersistentDomain(forName: suiteName) }
            defaults.set(true, forKey: "menuBarReminderPreviewEnabled")
            let store = UserPreferencesStore(defaults: defaults)
            #expect(store.menuBarDisplayMode == .nextReminder)
        }

        // 2. Legacy counter disabled -> .iconOnly
        do {
            let (defaults, suiteName) = makeIsolatedDefaults()
            defer { defaults.removePersistentDomain(forName: suiteName) }
            defaults.set(try JSONEncoder().encode("disabled"), forKey: "menuBarCounterType")
            let store = UserPreferencesStore(defaults: defaults)
            #expect(store.menuBarDisplayMode == .iconOnly)
        }

        // 3. Legacy counter today -> .iconAndCount
        do {
            let (defaults, suiteName) = makeIsolatedDefaults()
            defer { defaults.removePersistentDomain(forName: suiteName) }
            defaults.set(try JSONEncoder().encode("today"), forKey: "menuBarCounterType")
            let store = UserPreferencesStore(defaults: defaults)
            #expect(store.menuBarDisplayMode == .iconAndCount)
        }

        // 4. Explicit new key takes precedence over legacy keys
        do {
            let (defaults, suiteName) = makeIsolatedDefaults()
            defer { defaults.removePersistentDomain(forName: suiteName) }
            defaults.set(true, forKey: "menuBarReminderPreviewEnabled")
            defaults.set(MenuBarDisplayMode.iconOnly.rawValue, forKey: PreferencesStorageKey.menuBarDisplayMode)
            let store = UserPreferencesStore(defaults: defaults)
            #expect(store.menuBarDisplayMode == .iconOnly)
        }
    }
}
