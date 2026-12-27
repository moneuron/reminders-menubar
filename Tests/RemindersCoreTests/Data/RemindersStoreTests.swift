import Foundation
import RemindersCore
import Testing

@Suite("RemindersStore")
struct RemindersStoreTests {
    @MainActor
    private func makeIsolatedPreferences() -> (UserPreferencesStore, UserDefaults, String) {
        let suiteName = "com.remindersmenubar.storetests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let prefs = UserPreferencesStore(defaults: defaults)
        return (prefs, defaults, suiteName)
    }

    @Test("Single fetch on reload and ZERO refetches on sort/grouping/filter changes")
    @MainActor
    func singleFetchAndInMemoryRecompute() async {
        let (prefs, defaults, suiteName) = makeIsolatedPreferences()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let list1 = ListDescriptor(id: "l1", title: "Personal", isDefault: true)
        let list2 = ListDescriptor(id: "l2", title: "Work")
        let r1 = ReminderSnapshot(id: "r1", calendarId: "l1", title: "Alpha", tags: [ReminderTag("home")])
        let r2 = ReminderSnapshot(id: "r2", calendarId: "l2", title: "Beta", tags: [ReminderTag("work")])

        let repo = FakeRemindersRepository(
            lists: [list1, list2],
            reminders: [r1, r2],
            availableTags: [ReminderTag("home"), ReminderTag("work")]
        )
        let store = RemindersStore(repository: repo, preferences: prefs)
        defer { store.stop() }

        await store.reload()
        #expect(await repo.fetchCallCount == 1)
        #expect(store.lists.count == 2)
        #expect(store.list(for: "l1")?.title == "Personal")
        #expect(store.defaultListId == "l1")

        // Changing sorting, grouping, and filters must NOT trigger any EventKit refetch
        prefs.reminderSortingOrder = .oldestFirst
        prefs.sortRemindersByFlagAndPriority = false
        store.setGroupingMode(.list)
        store.toggleListFilter(listId: "l2")
        store.toggleTagFilter(ReminderTag("home"))
        store.clearTagFilters()
        store.selectAllLists()

        #expect(await repo.fetchCallCount == 1)
    }

    @Test("Saved calendar and tag filters are NEVER wiped when repository is unauthorized or returns empty lists")
    @MainActor
    func preservesSavedFiltersOnEmptyOrUnauthorized() async {
        let (prefs, defaults, suiteName) = makeIsolatedPreferences()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        prefs.calendarIdentifiersFilter = ["saved-list-a", "saved-list-b"]
        prefs.tagsFilter = ["important"]

        // Unauthorized repository
        let unauthRepo = FakeRemindersRepository(authorizationStatus: .notDetermined)
        let store1 = RemindersStore(repository: unauthRepo, preferences: prefs)
        await store1.reload()
        #expect(prefs.calendarIdentifiersFilter == ["saved-list-a", "saved-list-b"])
        #expect(prefs.tagsFilter == ["important"])
        store1.stop()

        // Authorized repository temporarily returning empty lists
        let emptyRepo = FakeRemindersRepository(authorizationStatus: .authorized, lists: [], reminders: [])
        let store2 = RemindersStore(repository: emptyRepo, preferences: prefs)
        await store2.reload()
        #expect(prefs.calendarIdentifiersFilter == ["saved-list-a", "saved-list-b"])
        #expect(prefs.tagsFilter == ["important"])
        store2.stop()
    }

    @Test("Overlapping reloads cancel stale fetch so newer snapshot wins")
    @MainActor
    func coalescedAndCancellableReload() async {
        let (prefs, defaults, suiteName) = makeIsolatedPreferences()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let list = ListDescriptor(id: "l1", title: "Personal", isDefault: true)
        let staleReminder = ReminderSnapshot(id: "stale", calendarId: "l1", title: "Stale")
        let freshReminder = ReminderSnapshot(id: "fresh", calendarId: "l1", title: "Fresh")

        let repo = FakeRemindersRepository(lists: [list], reminders: [staleReminder])
        await repo.setFetchDelay(nanoseconds: 120_000_000)

        let store = RemindersStore(repository: repo, preferences: prefs)
        defer { store.stop() }

        let firstReload = Task { await store.reload() }
        try? await Task.sleep(nanoseconds: 20_000_000)

        await repo.setFetchDelay(nanoseconds: 0)
        await repo.setSnapshot(RemindersFetchSnapshot(lists: [list], reminders: [freshReminder], availableTags: []))

        await store.reload()
        await firstReload.value

        #expect(store.allReminders.map(\.id) == ["fresh"])
    }

    @Test("Mutations propagate errors, handle subtask deletion/completion, and format copy text")
    @MainActor
    func mutationsErrorHandlingAndCopy() async {
        let (prefs, defaults, suiteName) = makeIsolatedPreferences()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let list = ListDescriptor(id: "l1", title: "Personal", isDefault: true)
        let subtask = ReminderSnapshot(id: "sub-1", calendarId: "l1", title: "Subtask", parentId: "p-1")
        let parent = ReminderSnapshot(id: "p-1", calendarId: "l1", title: "Parent", subtasks: [subtask])

        let repo = FakeRemindersRepository(lists: [list], reminders: [parent])
        let store = RemindersStore(repository: repo, preferences: prefs)
        defer { store.stop() }

        await store.reload()
        #expect(store.formattedCopyText(for: "p-1") == "Parent")

        // Delete subtask recursively
        await store.deleteReminder(id: "sub-1")
        #expect(await repo.deletedIds == ["sub-1"])
        #expect(store.allReminders.first?.subtasks.isEmpty == true)

        // Mutation error surfaces cleanly in lastError instead of being swallowed
        await repo.setFailNextMutation(AppError.saveFailed("Disk full"))
        await store.createReminder(ReminderDraft(title: "Failing", calendarId: "l1"))
        #expect(store.lastError == .saveFailed("Disk full"))

        store.dismissError()
        #expect(store.lastError == nil)

        // Toggle completion succeeds
        await store.toggleComplete(reminderId: "p-1", includeSubtasks: true)
        let calls = await repo.completedCalls
        #expect(calls.count == 1)
        #expect(calls[0].id == "p-1")
        #expect(calls[0].isCompleted == true)
        #expect(calls[0].includeSubtasks == true)
    }
}
