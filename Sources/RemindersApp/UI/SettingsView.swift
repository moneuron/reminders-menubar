import AppKit
import RemindersCore
import SwiftUI

public enum SettingsTab: String, Hashable, CaseIterable, Sendable {
    case general
    case menuBar
    case reminders
    case copy
    case shortcuts
    case about
}

/// Native macOS 26 Settings window using `.formStyle(.grouped)`.
public struct SettingsView: View {
    public let store: any RemindersStoreProtocol
    public let preferences: any PreferencesStoreProtocol
    public let launchAtLogin: any LaunchAtLoginControlling
    @Binding public var selectedTab: SettingsTab

    public init(
        store: any RemindersStoreProtocol,
        preferences: any PreferencesStoreProtocol,
        launchAtLogin: any LaunchAtLoginControlling,
        selectedTab: Binding<SettingsTab> = .constant(.general)
    ) {
        self.store = store
        self.preferences = preferences
        self.launchAtLogin = launchAtLogin
        _selectedTab = selectedTab
    }

    public var body: some View {
        TabView(selection: $selectedTab) {
            GeneralSettingsTab(
                store: store,
                preferences: preferences,
                launchAtLogin: launchAtLogin
            )
            .tabItem {
                Label("General", systemImage: "gearshape")
            }
            .tag(SettingsTab.general)

            MenuBarSettingsTab(preferences: preferences)
                .tabItem {
                    Label("Menu Bar", systemImage: "menubar.rectangle")
                }
                .tag(SettingsTab.menuBar)

            RemindersSettingsTab(store: store, preferences: preferences)
                .tabItem {
                    Label("Reminders", systemImage: "list.bullet")
                }
                .tag(SettingsTab.reminders)

            CopySettingsTab(preferences: preferences)
                .tabItem {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                .tag(SettingsTab.copy)

            ShortcutsSettingsTab()
                .tabItem {
                    Label("Shortcuts", systemImage: "keyboard")
                }
                .tag(SettingsTab.shortcuts)

            AboutSettingsTab()
                .tabItem {
                    Label("About", systemImage: "info.circle")
                }
                .tag(SettingsTab.about)
        }
        .frame(width: 560, height: 470)
    }
}

// MARK: - General

private struct GeneralSettingsTab: View {
    let store: any RemindersStoreProtocol
    let preferences: any PreferencesStoreProtocol
    let launchAtLogin: any LaunchAtLoginControlling

    var body: some View {
        Form {
            Section("Startup") {
                Toggle(
                    "Launch at login",
                    isOn: Binding(
                        get: { launchAtLogin.isEnabled },
                        set: { launchAtLogin.setEnabled($0) }
                    )
                )
                .disabled(launchAtLogin.status == .unavailable)

                if let errorMessage = launchAtLogin.lastErrorMessage {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if launchAtLogin.status == .requiresApproval {
                    Text("Launch at login needs approval in System Settings → General → Login Items.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if launchAtLogin.status == .unavailable {
                    Text("Launch at login is unavailable from this app location. Move Reminders MenuBar to Applications or add it manually in Login Items.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if launchAtLogin.status == .requiresApproval
                    || launchAtLogin.status == .unavailable
                    || launchAtLogin.lastErrorMessage != nil {
                    Button("Open Login Items Settings…") {
                        launchAtLogin.openSystemSettings()
                    }
                }
            }

            Section("Appearance") {
                Picker("Color scheme", selection: Binding(
                    get: { preferences.rmbColorScheme },
                    set: { preferences.rmbColorScheme = $0 }
                )) {
                    ForEach(RmbColorScheme.allCases, id: \.self) { scheme in
                        Text(scheme.title).tag(scheme)
                    }
                }

                Toggle(
                    "Reduce transparency",
                    isOn: Binding(
                        get: { !preferences.preferTransparentBackground || preferences.reduceTransparency },
                        set: { preferences.preferTransparentBackground = !$0 }
                    )
                )
                .disabled(preferences.reduceTransparency)
            }

            Section("Data") {
                HStack {
                    Text("Refresh reminders from Apple Reminders")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Reload Reminders") {
                        Task { await store.reload() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            launchAtLogin.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin.refresh()
        }
    }
}

// MARK: - Menu Bar

private struct MenuBarSettingsTab: View {
    let preferences: any PreferencesStoreProtocol

    var body: some View {
        let isCounterDisabled = preferences.menuBarCounterType == .disabled
        let isPreviewDisabled = !preferences.menuBarReminderPreviewEnabled

        Form {
            Section("Icon") {
                Picker("Menu bar icon", selection: Binding(
                    get: { preferences.reminderMenuBarIcon },
                    set: { preferences.reminderMenuBarIcon = $0 }
                )) {
                    ForEach(RmbIcon.allCases) { icon in
                        HStack(spacing: 6) {
                            Image(nsImage: RmbIconRenderer.image(for: icon))
                            Text(icon.displayName)
                        }
                        .tag(icon)
                    }
                }

                Toggle(
                    "Hide icon when count or preview is shown",
                    isOn: Binding(
                        get: { preferences.hideMenuBarIconWhenContentIsShown && (!isCounterDisabled || !isPreviewDisabled) },
                        set: { preferences.hideMenuBarIconWhenContentIsShown = $0 }
                    )
                )
                .disabled(isCounterDisabled && isPreviewDisabled)

                Toggle(
                    "Filter menu bar content by selected lists",
                    isOn: Binding(
                        get: { preferences.filterMenuBarContentByCalendar },
                        set: { preferences.filterMenuBarContentByCalendar = $0 }
                    )
                )
            }

            Section("Counter") {
                Picker("Show counter for", selection: Binding(
                    get: { preferences.menuBarCounterType },
                    set: { preferences.menuBarCounterType = $0 }
                )) {
                    ForEach(RmbMenuBarCounterType.allCases, id: \.self) { counterType in
                        Text(counterType.title).tag(counterType)
                    }
                }

                Toggle(
                    "Hide counter when reminder preview is shown",
                    isOn: Binding(
                        get: { preferences.hideCounterWhenReminderPreviewIsShown },
                        set: { preferences.hideCounterWhenReminderPreviewIsShown = $0 }
                    )
                )
                .disabled(isPreviewDisabled)
            }

            Section("Reminder Preview") {
                Toggle(
                    "Show upcoming reminder title in menu bar",
                    isOn: Binding(
                        get: { preferences.menuBarReminderPreviewEnabled },
                        set: { preferences.menuBarReminderPreviewEnabled = $0 }
                    )
                )

                Picker("Show before due time", selection: Binding(
                    get: { preferences.menuBarReminderPreviewTimeAhead },
                    set: { preferences.menuBarReminderPreviewTimeAhead = $0 }
                )) {
                    ForEach(RmbMenuBarPreviewTimeAhead.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
                .disabled(isPreviewDisabled)

                HStack {
                    Text("Maximum title length")
                    Spacer()
                    Slider(
                        value: Binding(
                            get: { Double(preferences.menuBarReminderPreviewMaxLength) },
                            set: { preferences.menuBarReminderPreviewMaxLength = Int($0) }
                        ),
                        in: 5...30,
                        step: 5
                    )
                    .frame(width: 150)
                    .disabled(isPreviewDisabled)

                    Text("\(preferences.menuBarReminderPreviewMaxLength)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 24, alignment: .trailing)
                }

                Toggle(
                    "Include untimed reminders due today",
                    isOn: Binding(
                        get: { preferences.menuBarReminderPreviewShowTodayReminders },
                        set: { preferences.menuBarReminderPreviewShowTodayReminders = $0 }
                    )
                )
                .disabled(isPreviewDisabled)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Reminders

private struct RemindersSettingsTab: View {
    let store: any RemindersStoreProtocol
    let preferences: any PreferencesStoreProtocol

    var body: some View {
        let writableLists = store.lists.filter(\.allowsContentModifications)
        let disambiguator = ListDisambiguator(lists: writableLists)
        let effectiveDefaultId = store.defaultListId ?? writableLists.first?.id ?? ""

        Form {
            Section("New Reminders") {
                if !writableLists.isEmpty {
                    Picker("Default list", selection: Binding(
                        get: { effectiveDefaultId },
                        set: { store.setDefaultListId($0) }
                    )) {
                        ForEach(writableLists) { list in
                            Text(disambiguator.displayTitle(for: list)).tag(list.id)
                        }
                    }
                }

                Toggle(
                    "Auto-suggest Today as due date",
                    isOn: Binding(
                        get: { preferences.autoSuggestToday },
                        set: { preferences.autoSuggestToday = $0 }
                    )
                )

                Toggle(
                    "Close popover after creating a reminder",
                    isOn: Binding(
                        get: { preferences.closePopoverAfterCreatingReminder },
                        set: { preferences.closePopoverAfterCreatingReminder = $0 }
                    )
                )
            }

            Section("Display & Grouping") {
                Picker("Group reminders by", selection: Binding(
                    get: { store.filter.groupingMode },
                    set: { store.setGroupingMode($0) }
                )) {
                    Text("Schedule (Today, Upcoming, Anytime)").tag(GroupingMode.schedule)
                    Text("List").tag(GroupingMode.list)
                }

                Toggle(
                    "Show notes on collapsed rows",
                    isOn: Binding(
                        get: { preferences.showNotesInReminderItem },
                        set: { preferences.showNotesInReminderItem = $0 }
                    )
                )

                Toggle(
                    "Show external links on collapsed rows",
                    isOn: Binding(
                        get: { preferences.showExternalLinksInReminderItem },
                        set: { preferences.showExternalLinksInReminderItem = $0 }
                    )
                )

                Toggle(
                    "Delay completion briefly to allow undo",
                    isOn: Binding(
                        get: { preferences.completionAnimationEnabled },
                        set: { preferences.completionAnimationEnabled = $0 }
                    )
                )
            }

            Section("Sorting") {
                Picker("Sort order", selection: Binding(
                    get: { preferences.reminderSortingOrder },
                    set: { preferences.reminderSortingOrder = $0 }
                )) {
                    ForEach(RmbSortingOrder.allCases, id: \.self) { order in
                        Text(order.title).tag(order)
                    }
                }

                Text(preferences.reminderSortingOrder.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle(
                    "Show reminders with due date on top",
                    isOn: Binding(
                        get: { preferences.showRemindersWithDueDateOnTop },
                        set: { preferences.showRemindersWithDueDateOnTop = $0 }
                    )
                )

                Toggle(
                    "Sort by flag and priority",
                    isOn: Binding(
                        get: { preferences.sortRemindersByFlagAndPriority },
                        set: { preferences.sortRemindersByFlagAndPriority = $0 }
                    )
                )
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Copy

private struct CopySettingsTab: View {
    let preferences: any PreferencesStoreProtocol

    var body: some View {
        let options = preferences.copyPropertyOptions
        let hasEnabled = options.contains(where: \.isEnabled)

        Form {
            Section("Properties to Copy (⌘C)") {
                ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                    HStack(spacing: 8) {
                        Button {
                            var updated = preferences.copyPropertyOptions
                            updated[index].isEnabled.toggle()
                            preferences.copyPropertyOptions = updated
                        } label: {
                            Image(systemName: option.isEnabled ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(option.isEnabled ? Color.accentColor : Color.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option.property.displayName)
                        .accessibilityValue(option.isEnabled ? "Enabled" : "Disabled")

                        Text(option.property.displayName)
                            .foregroundStyle(option.isEnabled ? .primary : .secondary)

                        Spacer()

                        Button {
                            moveOption(from: index, direction: -1)
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.caption)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(index == 0)
                        .opacity(index == 0 ? 0.3 : 1)
                        .accessibilityLabel("Move \(option.property.displayName) up")

                        Button {
                            moveOption(from: index, direction: 1)
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.caption)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(index == options.count - 1)
                        .opacity(index == options.count - 1 ? 0.3 : 1)
                        .accessibilityLabel("Move \(option.property.displayName) down")
                    }
                }

                Toggle(
                    "Include property names",
                    isOn: Binding(
                        get: { preferences.copyIncludePropertyNames },
                        set: { preferences.copyIncludePropertyNames = $0 }
                    )
                )
            }

            Section("Preview") {
                if hasEnabled {
                    Text(
                        ReminderCopyFormatter.previewText(
                            options: options,
                            includePropertyNames: preferences.copyIncludePropertyNames
                        )
                    )
                    .font(.system(.callout, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                } else {
                    Text("Enable at least one property above to copy reminders.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func moveOption(from index: Int, direction: Int) {
        let target = index + direction
        var updated = preferences.copyPropertyOptions
        guard updated.indices.contains(target) else { return }
        updated.swapAt(index, target)
        preferences.copyPropertyOptions = updated
    }
}

// MARK: - Shortcuts (In-App Shortcuts + Natural-Language Help — NO Global Shortcut UI)

private struct ShortcutsSettingsTab: View {
    var body: some View {
        Form {
            Section("Natural-Language Input") {
                syntaxRow(
                    tokens: ["today", ReminderDateFormatter.timeExampleString()],
                    description: "Set due date and optional time",
                    tint: UITheme.dateBlue
                )
                syntaxRow(
                    tokens: ["@work", "/personal"],
                    description: "Choose reminder list (autocomplete supported)",
                    tint: .primary
                )
                syntaxRow(
                    tokens: ["#tag"],
                    description: "Add one or more tags",
                    tint: UITheme.tagPurple
                )
                syntaxRow(
                    tokens: ["!", "!!", "!!!"],
                    description: "Set low, medium, or high priority",
                    tint: UITheme.priorityRed
                )
                syntaxRow(
                    tokens: ["!f"],
                    description: "Flag the reminder",
                    tint: UITheme.flagOrange
                )
                syntaxRow(
                    tokens: ["!u"],
                    description: "Mark as urgent",
                    tint: UITheme.urgentPurple
                )
                syntaxRow(
                    tokens: ["every day", "every week"],
                    description: "Set daily, weekly, monthly, or yearly repeat",
                    tint: UITheme.recurrenceTeal
                )
            }

            Section("In-App Keyboard Shortcuts") {
                shortcutRow("⌘N / ⌘F", "Focus add & search input")
                shortcutRow("↑ / ↓", "Navigate matches or autocomplete")
                shortcutRow("Return", "Add reminder (or edit selected match)")
                shortcutRow("Esc", "Dismiss editor, clear input, or close popover")
                shortcutRow("⌘C", "Copy selected or hovered reminder")
                shortcutRow("⌘⌫", "Delete selected reminder")
                shortcutRow("⌘.", "Toggle filters & options menu")
                shortcutRow("⌘R", "Reload reminders")
                shortcutRow("⌘,", "Open Settings")
            }
        }
        .formStyle(.grouped)
    }

    private func syntaxRow(tokens: [String], description: String, tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            HStack(spacing: 4) {
                ForEach(tokens, id: \.self) { token in
                    Text(token)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 4).fill(tint.opacity(0.12)))
                }
            }
            .frame(minWidth: 160, alignment: .leading)

            Text(description)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func shortcutRow(_ keys: String, _ description: String) -> some View {
        HStack {
            Text(description)
            Spacer()
            Text(keys)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - About (NO Check for Updates Button)

private struct AboutSettingsTab: View {
    private var versionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 12) {
            Spacer()

            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 96, height: 96)

            Text("Reminders MenuBar")
                .font(.title2.weight(.semibold))

            Text(versionText)
                .font(.callout)
                .foregroundStyle(.secondary)

            Text("Open-source software licensed under the GNU General Public License v3.0.\nBased on Reminders MenuBar by Rafael Damasceno.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Button("View on GitHub") {
                if let url = URL(string: "https://github.com/DamascenoRafael/reminders-menubar") {
                    NSWorkspace.shared.open(url)
                }
            }
            .padding(.top, 4)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
