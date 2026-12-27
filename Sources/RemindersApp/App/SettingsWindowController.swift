import AppKit
import RemindersCore
import SwiftUI

@MainActor
public final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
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

    public func open() {
        launchAtLogin.refresh()

        if let existing = window {
            NSApp.activate()
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let settingsView = SettingsView(
            store: store,
            preferences: preferences,
            launchAtLogin: launchAtLogin
        )
        let hosting = NSHostingController(rootView: settingsView)
        hosting.sizingOptions = [.preferredContentSize]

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
