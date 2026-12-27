import AppKit
import RemindersCore
import SwiftUI

/// Hook for wiring `@ui`'s SwiftUI views in Step 6 without coupling AppDelegate to concrete view files.
@MainActor
public enum AppViewFactory {
    public static var popoverBuilder: @MainActor (
        _ store: RemindersStore,
        _ preferences: UserPreferencesStore,
        _ onOpenSettings: @escaping @MainActor () -> Void,
        _ onClosePopover: @escaping @MainActor () -> Void
    ) -> AnyView = { store, _, onOpenSettings, _ in
        AnyView(
            VStack(spacing: 12) {
                Text("Reminders MenuBar")
                    .font(.headline)
                Text("\(store.allReminders.count) reminders loaded")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Settings") { onOpenSettings() }
                    Button("Quit") { NSApp.terminate(nil) }
                }
            }
            .padding(20)
            .frame(width: 340, height: 220)
        )
    }

    public static var settingsBuilder: @MainActor (
        _ preferences: UserPreferencesStore,
        _ launchAtLogin: LaunchAtLoginService,
        _ store: RemindersStore,
        _ initialTab: String?
    ) -> AnyView = { _, _, _, _ in
        AnyView(
            Text("Settings")
                .padding(24)
                .frame(width: 420, height: 300)
        )
    }

    public static func makePopoverView(
        store: RemindersStore,
        preferences: UserPreferencesStore,
        onOpenSettings: @escaping @MainActor () -> Void,
        onClosePopover: @escaping @MainActor () -> Void
    ) -> AnyView {
        popoverBuilder(store, preferences, onOpenSettings, onClosePopover)
    }

    public static func makeSettingsView(
        preferences: UserPreferencesStore,
        launchAtLogin: LaunchAtLoginService,
        store: RemindersStore,
        initialTab: String?
    ) -> AnyView {
        settingsBuilder(preferences, launchAtLogin, store, initialTab)
    }
}

@main
struct RemindersMenuBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
