import AppKit
import RemindersCore
import SwiftUI

@MainActor
public final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let makeContent: (_ initialTab: String?) -> AnyView

    public init(makeContent: @escaping (_ initialTab: String?) -> AnyView) {
        self.makeContent = makeContent
        super.init()
    }

    public func open(tab: String? = nil) {
        if let existing = window {
            existing.contentViewController = NSHostingController(rootView: makeContent(tab))
            NSApp.activate()
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let hosting = NSHostingController(rootView: makeContent(tab))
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
