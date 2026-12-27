import AppKit
import RemindersCore
import SwiftUI

/// Root SwiftUI view for the redesigned Reminders MenuBar popover.
/// Zero EventKit or RemindersService coupling — binds purely to `RemindersStoreProtocol`
/// and `PreferencesStoreProtocol` with pluggable `UnifiedInputHandler`.
public struct PopoverRootView: View {
    public let store: any RemindersStoreProtocol
    public let preferences: any PreferencesStoreProtocol
    public let inputHandler: UnifiedInputHandler
    public let onOpenSettings: () -> Void
    public let onClosePopover: () -> Void
    public let onQuit: () -> Void
    public let onCopyTargetChanged: ((String?, Bool, Bool) -> Void)?

    @State private var rawText = ""
    @State private var cursorUTF16 = 0
    @State private var programmaticRevision: UInt64 = 0
    @State private var programmaticCursorUTF16: Int?
    @State private var focusTrigger = UUID()
    @State private var selectAllOnFocus = false

    @State private var selectedMatchId: String?
    @State private var expandedReminderId: String?
    @State private var hoveredReminderId: String?
    @State private var selectedAutocompleteIndex: Int?
    @State private var autocompleteDismissed = false

    @State private var showingOverflowMenu = false
    @State private var copiedReminderId: String?
    @State private var copiedDismissTask: Task<Void, Never>?
    @State private var pendingDeleteReminder: ReminderSnapshot?

    @State private var inputHasTextSelection = false
    @State private var isInlineEditorTextFocused = false

    public init(
        store: any RemindersStoreProtocol,
        preferences: any PreferencesStoreProtocol,
        inputHandler: UnifiedInputHandler = .sampleDefault,
        onOpenSettings: @escaping () -> Void = {},
        onClosePopover: @escaping () -> Void = {},
        onQuit: @escaping () -> Void = { NSApp.terminate(nil) },
        onCopyTargetChanged: ((String?, Bool, Bool) -> Void)? = nil
    ) {
        self.store = store
        self.preferences = preferences
        self.inputHandler = inputHandler
        self.onOpenSettings = onOpenSettings
        self.onClosePopover = onClosePopover
        self.onQuit = onQuit
        self.onCopyTargetChanged = onCopyTargetChanged
    }

    public var body: some View {
        let lists = store.lists
        let knownTags = store.availableTags
        let defaultListId = store.defaultListId ?? lists.first(where: \.allowsContentModifications)?.id
        let isTransparent = preferences.isTransparencyEnabled

        let parsedDraft = inputHandler.parse(
            rawText,
            lists,
            knownTags,
            defaultListId,
            preferences.autoSuggestToday
        )
        let suggestions = autocompleteDismissed
            ? []
            : inputHandler.autocomplete(rawText, cursorUTF16, lists, knownTags)
        let isSearching = !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let searchMatches: [ReminderSnapshot] = isSearching
            ? inputHandler.search(rawText, parsedDraft, store.allReminders, lists, store.filter.showCompleted)
            : []
        let visibleIds = isSearching
            ? searchMatches.map(\.id)
            : flattenVisibleIds(from: store.sections)

        VStack(spacing: 0) {
            if store.authorizationStatus == .authorized {
                topBar(
                    parsedDraft: parsedDraft,
                    lists: lists,
                    defaultListId: defaultListId,
                    suggestions: suggestions,
                    visibleIds: visibleIds,
                    isTransparent: isTransparent
                )
            }

            if let error = store.lastError {
                errorBanner(error)
            }

            mainBody(
                isSearching: isSearching,
                searchMatches: searchMatches,
                parsedDraft: parsedDraft,
                isTransparent: isTransparent
            )
        }
        .frame(width: UITheme.popoverWidth, height: UITheme.popoverHeight)
        .background(UITheme.popoverBackground(isTransparent: isTransparent))
        .preferredColorScheme(preferences.rmbColorScheme.swiftUIColorScheme)
        .background(keyboardShortcutsLayer(visibleIds: visibleIds))
        .onAppear {
            focusInput(selectAll: false)
            notifyCopyContext()
        }
        .onChange(of: rawText) { _, _ in
            selectedMatchId = nil
            autocompleteDismissed = false
            selectedAutocompleteIndex = nil
            notifyCopyContext()
        }
        .onChange(of: selectedMatchId) { _, _ in notifyCopyContext() }
        .onChange(of: expandedReminderId) { _, _ in notifyCopyContext() }
        .onChange(of: hoveredReminderId) { _, _ in notifyCopyContext() }
        .onChange(of: inputHasTextSelection) { _, _ in notifyCopyContext() }
        .onChange(of: isInlineEditorTextFocused) { _, _ in notifyCopyContext() }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("rmbDidCopyReminder"))) { notification in
            if let reminderId = notification.object as? String {
                showCopiedBadge(for: reminderId)
            }
        }
        .confirmationDialog(
            "Delete Reminder?",
            isPresented: Binding(
                get: { pendingDeleteReminder != nil },
                set: { if !$0 { pendingDeleteReminder = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let target = pendingDeleteReminder {
                    performDelete(target)
                }
                pendingDeleteReminder = nil
            }
            Button("Cancel", role: .cancel) {
                pendingDeleteReminder = nil
            }
        } message: {
            if let target = pendingDeleteReminder {
                Text("\"\(target.title)\" will be permanently removed.")
            }
        }
    }

    // MARK: - Top Bar (Unified Input + Single "..." Menu)

    private func topBar(
        parsedDraft: UIParsedDraft,
        lists: [ListDescriptor],
        defaultListId: String?,
        suggestions: [UIAutocompleteSuggestion],
        visibleIds: [String],
        isTransparent: Bool
    ) -> some View {
        HStack(alignment: .top, spacing: 6) {
            UnifiedInputFieldView(
                text: $rawText,
                highlightedSpans: parsedDraft.highlightSpans,
                parsedDraft: parsedDraft,
                lists: lists,
                defaultListId: defaultListId,
                hasSelectedMatch: selectedMatchId != nil,
                isTransparent: isTransparent,
                programmaticRevision: programmaticRevision,
                programmaticCursorUTF16: programmaticCursorUTF16,
                focusTrigger: focusTrigger,
                selectAllOnFocus: selectAllOnFocus,
                autocompleteSuggestions: suggestions,
                selectedAutocompleteIndex: selectedAutocompleteIndex,
                onCursorChange: { cursorUTF16 = $0 },
                onKeyCommand: { key in
                    handleInputKey(
                        key,
                        parsedDraft: parsedDraft,
                        defaultListId: defaultListId,
                        suggestions: suggestions,
                        visibleIds: visibleIds
                    )
                },
                onSelectAutocomplete: { index in
                    acceptAutocomplete(at: index, suggestions: suggestions)
                },
                onClearText: { clearInput() },
                onHasTextSelectionChange: { inputHasTextSelection = $0 },
                onFocusChange: { _ in }
            )

            overflowMenuButton(isTransparent: isTransparent)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private func overflowMenuButton(isTransparent: Bool) -> some View {
        let hasActiveFilters = store.filter.selectedListIds != nil || !store.filter.selectedTags.isEmpty
        return Button {
            showingOverflowMenu.toggle()
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(showingOverflowMenu ? Color.accentColor : Color.secondary)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(showingOverflowMenu ? UITheme.selectedRowBackground() : UITheme.inputBackground(isTransparent: isTransparent))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                    )

                if hasActiveFilters {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 6, height: 6)
                        .offset(x: -4, y: 4)
                }
            }
        }
        .buttonStyle(.plain)
        .help("Filter & Menu (⌘.)")
        .accessibilityLabel(hasActiveFilters ? "Options and filters (active)" : "Options and filters")
        .popover(isPresented: $showingOverflowMenu, arrowEdge: .bottom) {
            OverflowMenuPopover(
                store: store,
                onReload: {
                    Task { await store.reload() }
                },
                onOpenSettings: {
                    showingOverflowMenu = false
                    onOpenSettings()
                },
                onQuit: {
                    showingOverflowMenu = false
                    onQuit()
                }
            )
        }
    }

    // MARK: - Main Content

    @ViewBuilder
    private func mainBody(
        isSearching: Bool,
        searchMatches: [ReminderSnapshot],
        parsedDraft: UIParsedDraft,
        isTransparent: Bool
    ) -> some View {
        switch store.authorizationStatus {
        case .notDetermined, .denied, .restricted:
            AuthorizationRequiredView(
                status: store.authorizationStatus,
                onRequestAccess: {
                    Task { await store.requestAuthorization() }
                }
            )
        case .authorized:
            if store.lists.isEmpty {
                EmptyListsView()
            } else if isSearching {
                if searchMatches.isEmpty {
                    emptySearchView(parsedDraft: parsedDraft)
                } else {
                    ReminderListView(
                        sections: [
                            ReminderSection(
                                id: "search-results",
                                kind: .today,
                                title: "Matches",
                                reminders: searchMatches
                            )
                        ],
                        showSectionHeaders: false,
                        store: store,
                        preferences: preferences,
                        selectedReminderId: selectedMatchId,
                        expandedReminderId: expandedReminderId,
                        copiedReminderId: copiedReminderId,
                        isTransparent: isTransparent,
                        onSelect: { toggleExpand($0) },
                        onHoverChanged: { id, hovering in updateHover(id: id, hovering: hovering) },
                        onCopy: { copyReminder($0) },
                        onRequestDelete: { pendingDeleteReminder = $0 },
                        onCloseEditor: {
                            expandedReminderId = nil
                            isInlineEditorTextFocused = false
                            focusInput(selectAll: false)
                        },
                        onEditorTextFocusChanged: { isInlineEditorTextFocused = $0 }
                    )
                }
            } else if store.sections.isEmpty {
                emptyFilteredStateView
            } else {
                ReminderListView(
                    sections: store.sections,
                    showSectionHeaders: true,
                    store: store,
                    preferences: preferences,
                    selectedReminderId: selectedMatchId,
                    expandedReminderId: expandedReminderId,
                    copiedReminderId: copiedReminderId,
                    isTransparent: isTransparent,
                    onSelect: { toggleExpand($0) },
                    onHoverChanged: { id, hovering in updateHover(id: id, hovering: hovering) },
                    onCopy: { copyReminder($0) },
                    onRequestDelete: { pendingDeleteReminder = $0 },
                    onCloseEditor: {
                        expandedReminderId = nil
                        isInlineEditorTextFocused = false
                        focusInput(selectAll: false)
                    },
                    onEditorTextFocusChanged: { isInlineEditorTextFocused = $0 }
                )
            }
        }
    }

    private func emptySearchView(parsedDraft: UIParsedDraft) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(.tertiary)
            Text("No matching reminders")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            if parsedDraft.canCreate {
                Text("Press Return to add \"\(parsedDraft.cleanTitle)\"")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyFilteredStateView: some View {
        let isFiltered = store.filter.selectedListIds != nil || !store.filter.selectedTags.isEmpty
        return VStack(spacing: 8) {
            Spacer()
            Image(systemName: isFiltered ? "line.3.horizontal.decrease.circle" : "checkmark.circle")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.tertiary)
            Text(isFiltered ? "No reminders match your filters" : "All clear")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            if isFiltered {
                Button("Show All Lists & Tags") {
                    store.selectAllLists()
                    store.clearTagFilters()
                }
                .buttonStyle(.link)
                .font(.system(size: 12))
            } else {
                Text("Type above and press Return to add a reminder.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorBanner(_ error: AppError) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(.orange)
            Text(error.localizedDescription)
                .font(.system(size: 11))
                .lineLimit(2)
            Spacer()
            Button {
                store.dismissError()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss error")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.orange.opacity(0.12))
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    // MARK: - Keyboard Shortcuts Layer (In-app only, zero global shortcut)

    private func keyboardShortcutsLayer(visibleIds: [String]) -> some View {
        ZStack {
            Button("") { focusInput(selectAll: false) }
                .keyboardShortcut("n", modifiers: .command)

            Button("") { focusInput(selectAll: true) }
                .keyboardShortcut("f", modifiers: .command)

            Button("") { showingOverflowMenu.toggle() }
                .keyboardShortcut(".", modifiers: .command)

            Button("") { onOpenSettings() }
                .keyboardShortcut(",", modifiers: .command)

            Button("") { Task { await store.reload() } }
                .keyboardShortcut("r", modifiers: .command)

            Button("") { handleCopyShortcut() }
                .keyboardShortcut("c", modifiers: .command)
                .disabled(inputHasTextSelection || isInlineEditorTextFocused)

            Button("") { handleDeleteShortcut() }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(isInlineEditorTextFocused || (expandedReminderId == nil && selectedMatchId == nil))
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    // MARK: - Input & Navigation Logic

    private func handleInputKey(
        _ key: UnifiedInputKeyCommand,
        parsedDraft: UIParsedDraft,
        defaultListId: String?,
        suggestions: [UIAutocompleteSuggestion],
        visibleIds: [String]
    ) -> Bool {
        switch key {
        case .arrowDown:
            if !suggestions.isEmpty {
                let count = min(suggestions.count, 6)
                if let current = selectedAutocompleteIndex {
                    selectedAutocompleteIndex = (current + 1) % count
                } else {
                    selectedAutocompleteIndex = 0
                }
                return true
            }
            guard !visibleIds.isEmpty else { return false }
            if let current = selectedMatchId, let idx = visibleIds.firstIndex(of: current) {
                selectedMatchId = visibleIds[min(idx + 1, visibleIds.count - 1)]
            } else {
                selectedMatchId = visibleIds.first
            }
            return true

        case .arrowUp:
            if !suggestions.isEmpty {
                let count = min(suggestions.count, 6)
                if let current = selectedAutocompleteIndex {
                    selectedAutocompleteIndex = current == 0 ? count - 1 : current - 1
                } else {
                    selectedAutocompleteIndex = count - 1
                }
                return true
            }
            guard let current = selectedMatchId, let idx = visibleIds.firstIndex(of: current) else {
                return false
            }
            selectedMatchId = idx == 0 ? nil : visibleIds[idx - 1]
            return true

        case .tab:
            guard !suggestions.isEmpty else { return false }
            acceptAutocomplete(at: selectedAutocompleteIndex ?? 0, suggestions: suggestions)
            return true

        case .returnKey:
            if !suggestions.isEmpty {
                acceptAutocomplete(at: selectedAutocompleteIndex ?? 0, suggestions: suggestions)
                return true
            }
            if let selectedId = selectedMatchId {
                withAnimation(.easeInOut(duration: 0.15)) {
                    expandedReminderId = selectedId
                }
                return true
            }
            if let draft = parsedDraft.toReminderDraft(fallbackCalendarId: defaultListId) {
                clearInput()
                Task {
                    await store.createReminder(draft)
                    if preferences.closePopoverAfterCreatingReminder {
                        onClosePopover()
                    }
                }
                return true
            }
            return true

        case .escape:
            if !suggestions.isEmpty {
                autocompleteDismissed = true
                selectedAutocompleteIndex = nil
                return true
            }
            if expandedReminderId != nil {
                withAnimation(.easeInOut(duration: 0.15)) {
                    expandedReminderId = nil
                }
                isInlineEditorTextFocused = false
                return true
            }
            if selectedMatchId != nil {
                selectedMatchId = nil
                return true
            }
            if !rawText.isEmpty {
                clearInput()
                return true
            }
            onClosePopover()
            return true
        }
    }

    private func acceptAutocomplete(at index: Int, suggestions: [UIAutocompleteSuggestion]) {
        guard suggestions.indices.contains(index) else { return }
        let suggestion = suggestions[index]
        let nsText = rawText as NSString
        guard suggestion.replacementRange.location != NSNotFound,
              NSMaxRange(suggestion.replacementRange) <= nsText.length else {
            return
        }
        let insertion = "\(suggestion.insertToken) "
        let updated = nsText.replacingCharacters(in: suggestion.replacementRange, with: insertion)
        let newCursor = suggestion.replacementRange.location + (insertion as NSString).length
        rawText = updated
        cursorUTF16 = newCursor
        programmaticCursorUTF16 = newCursor
        programmaticRevision &+= 1
        selectedAutocompleteIndex = nil
        autocompleteDismissed = false
    }

    private func clearInput() {
        rawText = ""
        cursorUTF16 = 0
        programmaticCursorUTF16 = 0
        programmaticRevision &+= 1
        selectedMatchId = nil
        selectedAutocompleteIndex = nil
        autocompleteDismissed = false
    }

    private func focusInput(selectAll: Bool) {
        selectAllOnFocus = selectAll
        focusTrigger = UUID()
    }

    // MARK: - Selection, Copy & Delete Actions

    private func toggleExpand(_ reminder: ReminderSnapshot) {
        withAnimation(.easeInOut(duration: 0.16)) {
            if expandedReminderId == reminder.id {
                expandedReminderId = nil
                isInlineEditorTextFocused = false
            } else {
                expandedReminderId = reminder.id
                selectedMatchId = reminder.id
            }
        }
    }

    private func updateHover(id: String, hovering: Bool) {
        if hovering {
            hoveredReminderId = id
        } else if hoveredReminderId == id {
            hoveredReminderId = nil
        }
    }

    private func handleCopyShortcut() {
        guard !inputHasTextSelection, !isInlineEditorTextFocused else { return }
        guard let targetId = expandedReminderId ?? selectedMatchId ?? hoveredReminderId else { return }
        copyReminder(id: targetId)
    }

    private func copyReminder(_ reminder: ReminderSnapshot) {
        copyReminder(id: reminder.id)
    }

    private func copyReminder(id: String) {
        guard let text = store.formattedCopyText(for: id), !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        showCopiedBadge(for: id)
    }

    private func showCopiedBadge(for id: String) {
        copiedReminderId = id
        copiedDismissTask?.cancel()
        copiedDismissTask = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled && copiedReminderId == id {
                copiedReminderId = nil
            }
        }
    }

    private func handleDeleteShortcut() {
        guard !isInlineEditorTextFocused else { return }
        guard let targetId = expandedReminderId ?? selectedMatchId,
              let snapshot = findSnapshot(id: targetId, in: store.allReminders) else {
            return
        }
        pendingDeleteReminder = snapshot
    }

    private func performDelete(_ reminder: ReminderSnapshot) {
        if expandedReminderId == reminder.id {
            expandedReminderId = nil
            isInlineEditorTextFocused = false
        }
        if selectedMatchId == reminder.id {
            selectedMatchId = nil
        }
        Task {
            await store.deleteReminder(id: reminder.id)
        }
    }

    private func notifyCopyContext() {
        let targetId = expandedReminderId ?? selectedMatchId ?? hoveredReminderId
        onCopyTargetChanged?(targetId, inputHasTextSelection, isInlineEditorTextFocused)
    }

    private func flattenVisibleIds(from sections: [ReminderSection]) -> [String] {
        var ids: [String] = []
        func appendWithSubtasks(_ item: ReminderSnapshot) {
            ids.append(item.id)
            for child in item.subtasks {
                appendWithSubtasks(child)
            }
        }
        for section in sections {
            for item in section.reminders {
                appendWithSubtasks(item)
            }
        }
        return ids
    }

    private func findSnapshot(id: String, in items: [ReminderSnapshot]) -> ReminderSnapshot? {
        for item in items {
            if item.id == id { return item }
            if let child = findSnapshot(id: id, in: item.subtasks) { return child }
        }
        return nil
    }
}

// MARK: - Empty / Authorization Views

private struct AuthorizationRequiredView: View {
    let status: RemindersAuthorizationStatus
    let onRequestAccess: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "checklist")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.secondary)

            Text("Reminders Access Required")
                .font(.system(size: 14, weight: .semibold))

            Text("Allow Reminders MenuBar to access your Reminders to view and edit tasks.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            if status == .notDetermined {
                Button("Allow Access", action: onRequestAccess)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .padding(.top, 4)
            } else {
                Button("Open Privacy Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .padding(.top, 4)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct EmptyListsView: View {
    var body: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "tray")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.tertiary)
            Text("No Reminder Lists")
                .font(.system(size: 13, weight: .medium))
            Text("Create a list in Apple Reminders to get started.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            if let url = URL(string: "x-apple-reminderkit://") {
                Button("Open Apple Reminders") {
                    NSWorkspace.shared.open(url)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .padding(.top, 4)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
