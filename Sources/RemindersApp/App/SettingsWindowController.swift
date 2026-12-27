import AppKit
import Observation
import RemindersCore
import SwiftUI

@MainActor
@Observable
final class SettingsTabState {
    var selectedTab: SettingsTab = .general
}

private struct SettingsHostView: View {
    let store: any RemindersStoreProtocol
    let preferences: any PreferencesStoreProtocol
    let launchAtLogin: any LaunchAtLoginControlling
    @Bindable var tabState: SettingsTabState

    var body: some View {
        SettingsView(
            store: store,
            preferences: preferences,
            launchAtLogin: launchAtLogin,
            selectedTab: $tabState.selectedTab
        )
        .preferredColorScheme(preferences.rmbColorScheme.swiftUIColorScheme)
    }
}

@MainActor
public final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let tabState = SettingsTabState()
    private let store: any RemindersStoreProtocol
    private let preferences: any PreferencesStoreProtocol
    private let launchAtLogin: any LaunchAtLoginControlling

    public init(
        store: any RemindersStoreProtocol,
        preferences: any PreferencesStoreProtocol,
        launchAtLogin: any LaunchAtLoginControlling
    ) {
        self.store = store
        self.preferences = preferences
        self.launchAtLogin = launchAtLogin
        super.init()
    }

    public func open(tab: SettingsTab = .general) {
        tabState.selectedTab = tab

        if let existing = window {
            NSApp.activate()
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let hostView = SettingsHostView(
            store: store,
            preferences: preferences,
            launchAtLogin: launchAtLogin,
            tabState: tabState
        )
        let hosting = NSHostingController(rootView: hostView)
        let newWindow = NSWindow(contentViewController: hosting)
        newWindow.title = "Settings"
        newWindow.styleMask = [.titled, .closable]
        newWindow.isReleasedWhenClosed = false
        newWindow.center()
        newWindow.delegate = self

        self.window = newWindow
        NSApp.activate()
        newWindow.makeKeyAndOrderFront(nil)
    }

    public func close() {
        window?.close()
    }
}
