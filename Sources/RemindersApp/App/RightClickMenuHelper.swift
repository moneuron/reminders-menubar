import AppKit
import Foundation

@MainActor
public final class RightClickMenuHelper: NSObject {
    private let onReload: () -> Void
    private let onOpenSettings: () -> Void
    private let onOpenAbout: () -> Void
    private let onQuit: () -> Void

    public init(
        onReload: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onOpenAbout: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.onReload = onReload
        self.onOpenSettings = onOpenSettings
        self.onOpenAbout = onOpenAbout
        self.onQuit = onQuit
        super.init()
    }

    public func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(makeItem(
            title: "Reload Reminders",
            action: #selector(handleReload),
            symbolName: "arrow.clockwise"
        ))
        menu.addItem(.separator())
        menu.addItem(makeItem(
            title: "Settings…",
            action: #selector(handleOpenSettings),
            symbolName: "gearshape"
        ))
        menu.addItem(makeItem(
            title: "About Reminders MenuBar",
            action: #selector(handleOpenAbout),
            symbolName: "info.circle"
        ))
        menu.addItem(.separator())
        menu.addItem(makeItem(
            title: "Quit",
            action: #selector(handleQuit),
            symbolName: "xmark.rectangle"
        ))
        return menu
    }

    private func makeItem(title: String, action: Selector, symbolName: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        return item
    }

    @objc private func handleReload() {
        onReload()
    }

    @objc private func handleOpenSettings() {
        onOpenSettings()
    }

    @objc private func handleOpenAbout() {
        onOpenAbout()
    }

    @objc private func handleQuit() {
        onQuit()
    }
}
