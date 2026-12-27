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

    @Test("Single fetch on reload and ZERO refetches on display mode, grouping, or filter changes")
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

        // Changing display mode, grouping, and filters must NOT trigger any EventKit refetch
        prefs.menuBarDisplayMode = .nextReminder
        prefs.menuBarDisplayMode = .iconOnly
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

        let unauthRepo = FakeRemindersRepository(authorizationStatus: .notDetermined)
        let store1 = RemindersStore(repository: unauthRepo, preferences: prefs)
        await store1.reload()
        #expect(prefs.calendarIdentifiersFilter == ["saved-list-a", "saved-list-b"])
        #expect(prefs.tagsFilter == ["important"])
        store1.stop()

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

        await store.deleteReminder(id: "sub-1")
        #expect(await repo.deletedIds == ["sub-1"])
        #expect(store.allReminders.first?.subtasks.isEmpty == true)

        await repo.setFailNextMutation(AppError.saveFailed("Disk full"))
        await store.createReminder(ReminderDraft(title: "Failing", calendarId: "l1"))
        #expect(store.lastError == .saveFailed("Disk full"))

        store.dismissError()
        #expect(store.lastError == nil)

        await store.toggleComplete(reminderId: "p-1", includeSubtasks: true)
        let calls = await repo.completedCalls
        #expect(calls.count == 1)
        #expect(calls[0].id == "p-1")
        #expect(calls[0].isCompleted == true)
        #expect(calls[0].includeSubtasks == true)
    }

    @Test("Lossless completion Undo restores exact prior completion state for parent and mixed subtasks")
    @MainActor
    func losslessCompletionUndo() async {
        let (prefs, defaults, suiteName) = makeIsolatedPreferences()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let list = ListDescriptor(id: "l1", title: "Personal", isDefault: true)
        let alreadyDoneSub = ReminderSnapshot(
            id: "sub-done",
            calendarId: "l1",
            title: "Already done",
            isCompleted: true,
            parentId: "p-1"
        )
        let openSub = ReminderSnapshot(
            id: "sub-open",
            calendarId: "l1",
            title: "Still open",
            isCompleted: false,
            parentId: "p-1"
        )
        let parent = ReminderSnapshot(
            id: "p-1",
            calendarId: "l1",
            title: "Weekly groceries",
            isCompleted: false,
            subtasks: [alreadyDoneSub, openSub]
        )

        let repo = FakeRemindersRepository(lists: [list], reminders: [parent])
        let store = RemindersStore(
            repository: repo,
            preferences: prefs,
            undoDismissNanoseconds: 5_000_000_000
        )
        defer { store.stop() }

        await store.reload()

        // Complete parent with subtasks
        await store.toggleComplete(reminderId: "p-1", includeSubtasks: true)

        let undo = store.pendingCompletionUndo
        #expect(undo != nil)
        #expect(undo?.reminderId == "p-1")
        #expect(undo?.title == "Weekly groceries")
        #expect(undo?.didComplete == true)
        #expect(undo?.previousStates == [
            ReminderCompletionState(reminderId: "p-1", wasCompleted: false),
            ReminderCompletionState(reminderId: "sub-done", wasCompleted: true),
            ReminderCompletionState(reminderId: "sub-open", wasCompleted: false),
        ])
        #expect(store.allReminders.first?.isCompleted == true)
        #expect(store.allReminders.first?.subtasks.allSatisfy(\.isCompleted) == true)

        // Undo MUST restore parent -> false, sub-done -> true (preserved!), sub-open -> false!
        await store.undoLastCompletion()

        #expect(store.pendingCompletionUndo == nil)
        let restoredParent = store.allReminders.first
        #expect(restoredParent?.isCompleted == false)
        #expect(restoredParent?.subtasks.first(where: { $0.id == "sub-done" })?.isCompleted == true)
        #expect(restoredParent?.subtasks.first(where: { $0.id == "sub-open" })?.isCompleted == false)
    }

    @Test("Completion Undo auto-dismisses after timeout")
    @MainActor
    func completionUndoAutoDismisses() async {
        let (prefs, defaults, suiteName) = makeIsolatedPreferences()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let list = ListDescriptor(id: "l1", title: "Personal", isDefault: true)
        let r1 = ReminderSnapshot(id: "r1", calendarId: "l1", title: "Call mom")

        let repo = FakeRemindersRepository(lists: [list], reminders: [r1])
        let store = RemindersStore(
            repository: repo,
            preferences: prefs,
            undoDismissNanoseconds: 40_000_000
        )
        defer { store.stop() }

        await store.reload()
        await store.toggleComplete(reminderId: "r1", includeSubtasks: false)
        #expect(store.pendingCompletionUndo != nil)

        try? await Task.sleep(nanoseconds: 100_000_000)
        #expect(store.pendingCompletionUndo == nil)
    }
}
