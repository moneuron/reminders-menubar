import AppKit
import Foundation
import RemindersCore
import SwiftUI

/// Composition root and NSApplicationDelegate for Reminders MenuBar.
/// Zero static `AppDelegate.shared` dependencies: all services are owned here and injected cleanly.
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    public let preferences: UserPreferencesStore
    public let repository: EventKitRepository
    public let store: RemindersStore
    public let launchAtLogin: LaunchAtLoginService
    public let copyShortcutMonitor: CopyShortcutMonitor
    public let inputHandler: UnifiedInputHandler

    private var statusBarController: StatusBarController?
    private var settingsWindowController: SettingsWindowController?
    private nonisolated(unsafe) var accessibilityObserver: NSObjectProtocol?

    public override init() {
        let initialReduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let prefs = UserPreferencesStore(
            defaults: .standard,
            reduceTransparency: initialReduceTransparency
        )
        let repo = EventKitRepository()
        let remindersStore = RemindersStore(repository: repo, preferences: prefs)
        let loginService = LaunchAtLoginService()
        let copyMonitor = CopyShortcutMonitor()

        self.preferences = prefs
        self.repository = repo
        self.store = remindersStore
        self.launchAtLogin = loginService
        self.copyShortcutMonitor = copyMonitor
        self.inputHandler = UnifiedInputHandler.live()
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        observeReduceTransparency()

        let settingsController = SettingsWindowController(
            store: store,
            preferences: preferences,
            launchAtLogin: launchAtLogin
        )
        self.settingsWindowController = settingsController

        let menuHelper = RightClickMenuHelper(
            onReload: { [weak self] in
                guard let self else { return }
                Task { await self.store.reload() }
            },
            onOpenSettings: { [weak self] in
                self?.settingsWindowController?.open(tab: .general)
            },
            onOpenAbout: { [weak self] in
                self?.settingsWindowController?.open(tab: .about)
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        let statusBar = StatusBarController(
            store: store,
            rightClickMenuHelper: menuHelper,
            popoverSize: NSSize(width: UITheme.popoverWidth, height: UITheme.popoverHeight)
        ) { [weak self] in
            guard let self else { return NSHostingController(rootView: AnyView(EmptyView())) }
            let rootView = PopoverRootView(
                store: self.store,
                preferences: self.preferences,
                inputHandler: self.inputHandler,
                onOpenSettings: { [weak self] in
                    self?.statusBarController?.closePopover()
                    self?.settingsWindowController?.open(tab: .general)
                },
                onClosePopover: { [weak self] in
                    self?.statusBarController?.closePopover()
                },
                onQuit: {
                    NSApp.terminate(nil)
                },
                onCopyTargetChanged: { [weak self] targetId, hasSelection, editorFocused in
                    self?.copyShortcutMonitor.updateContext(
                        targetReminderId: targetId,
                        inputHasTextSelection: hasSelection,
                        isInlineEditorTextFocused: editorFocused
                    )
                }
            )
            return NSHostingController(rootView: rootView)
        }
        self.statusBarController = statusBar
        statusBar.applyAppearance(colorScheme: preferences.rmbColorScheme)
        statusBar.onPopoverDidClose = { [weak self] in
            self?.copyShortcutMonitor.clearContext()
        }

        store.onMenuBarPresentationChange = { [weak self] presentation in
            guard let self else { return }
            self.statusBarController?.applyPresentation(presentation)
            self.statusBarController?.applyAppearance(colorScheme: self.preferences.rmbColorScheme)
        }

        copyShortcutMonitor.isPopoverKeyWindow = { [weak self] in
            self?.statusBarController?.isPopoverKeyWindow ?? false
        }
        copyShortcutMonitor.onCopyReminderId = { [weak self] reminderId in
            guard let self, let text = self.store.formattedCopyText(for: reminderId) else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            NotificationCenter.default.post(
                name: Notification.Name("rmbDidCopyReminder"),
                object: reminderId
            )
        }
        copyShortcutMonitor.start()

        store.start()
    }

    public func applicationWillTerminate(_ notification: Notification) {
        store.stop()
        statusBarController?.stop()
        copyShortcutMonitor.stop()
        if let observer = accessibilityObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            accessibilityObserver = nil
        }
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func observeReduceTransparency() {
        accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.preferences.reduceTransparency =
                    NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
            }
        }
    }
}
