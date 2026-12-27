import AppKit
import Foundation
import RemindersCore

@MainActor
public final class StatusBarController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let store: RemindersStore
    private let rightClickMenuHelper: RightClickMenuHelper
    private let makePopoverContent: () -> NSViewController

    private var didCloseDate: Date = .distantPast
    private var desiredPopoverHeight: CGFloat
    private nonisolated(unsafe) var globalClickMonitor: Any?
    private nonisolated(unsafe) var localClickMonitor: Any?

    public var onPopoverDidClose: (() -> Void)?

    public var isPopoverKeyWindow: Bool {
        guard popover.isShown,
              let popoverWindow = popover.contentViewController?.view.window else {
            return false
        }
        return NSApp.keyWindow === popoverWindow
    }

    public init(
        store: RemindersStore,
        rightClickMenuHelper: RightClickMenuHelper,
        initialPopoverHeight: CGFloat = 180,
        makePopoverContent: @escaping () -> NSViewController
    ) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        self.store = store
        self.rightClickMenuHelper = rightClickMenuHelper
        self.makePopoverContent = makePopoverContent
        self.desiredPopoverHeight = min(max(initialPopoverHeight, UITheme.popoverMinHeight), UITheme.popoverMaxHeight)
        super.init()

        popover.contentSize = NSSize(width: UITheme.popoverWidth, height: desiredPopoverHeight)
        popover.animates = false
        popover.behavior = .transient
        popover.delegate = self

        configureButton()
        applyPresentation(store.menuBarPresentation)
    }

    public func applyPresentation(_ presentation: MenuBarPresentation) {
        guard let button = statusItem.button else { return }
        button.title = presentation.buttonTitle
        button.image = RmbIconLoader.menuBarIcon()
    }

    public func updatePopoverHeight(_ height: CGFloat) {
        let clamped = ceil(min(max(height, UITheme.popoverMinHeight), UITheme.popoverMaxHeight))
        guard abs(desiredPopoverHeight - clamped) >= 1 || abs(popover.contentSize.height - clamped) >= 1 else {
            return
        }
        desiredPopoverHeight = clamped

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let target = self.desiredPopoverHeight
            guard abs(self.popover.contentSize.height - target) >= 1
                    || abs(self.popover.contentSize.width - UITheme.popoverWidth) >= 1 else {
                return
            }
            self.popover.contentSize = NSSize(width: UITheme.popoverWidth, height: target)
        }
    }

    public func closePopover() {
        guard popover.isShown else { return }
        popover.performClose(nil)
    }

    public func stop() {
        stopOutsideClickMonitors()
    }

    deinit {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let monitor = localClickMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    // MARK: - Button & Popover Actions

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.imagePosition = .imageLeading
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.target = self
        button.action = #selector(handleStatusBarClick)
    }

    @objc private func handleStatusBarClick() {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseUp {
            showRightClickMenu()
        } else {
            togglePopover()
        }
    }

    private func showRightClickMenu() {
        let menu = rightClickMenuHelper.buildMenu()
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    public func togglePopover() {
        if store.authorizationStatus != .authorized {
            Task { [weak self] in
                guard let self else { return }
                await self.store.requestAuthorization()
                if self.store.authorizationStatus == .authorized {
                    self.openPopover()
                } else {
                    self.presentNoAuthorizationAlert()
                }
            }
            return
        }

        if popover.isShown || Date().timeIntervalSince(didCloseDate) < 0.05 {
            didCloseDate = .distantPast
            popover.performClose(statusItem.button)
        } else {
            openPopover()
        }
    }

    private func openPopover() {
        guard let button = statusItem.button else { return }
        if popover.contentViewController == nil {
            popover.contentViewController = makePopoverContent()
        }
        popover.contentSize = NSSize(width: UITheme.popoverWidth, height: desiredPopoverHeight)
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    // MARK: - NSPopoverDelegate

    public func popoverDidShow(_ notification: Notification) {
        startOutsideClickMonitors()
    }

    public func popoverDidClose(_ notification: Notification) {
        didCloseDate = Date()
        stopOutsideClickMonitors()
        onPopoverDidClose?()
    }

    // MARK: - Outside-Click Fallback Monitors

    private func startOutsideClickMonitors() {
        stopOutsideClickMonitors()

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, self.isClickOutsidePopover(event: event) else { return }
                self.popover.performClose(nil)
            }
        }

        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            let shouldClose = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.isClickOutsidePopover(event: event) else { return false }
                self.popover.performClose(nil)
                return true
            }
            return shouldClose ? nil : event
        }
    }

    private func stopOutsideClickMonitors() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
        if let monitor = localClickMonitor {
            NSEvent.removeMonitor(monitor)
            localClickMonitor = nil
        }
    }

    private func isClickOutsidePopover(event: NSEvent) -> Bool {
        guard popover.isShown else { return false }
        let mouseLocation = NSEvent.mouseLocation

        if isMouseInsideStatusBarButton(mouseLocation) {
            return false
        }
        if let popoverWindow = popover.contentViewController?.view.window,
           popoverWindow.frame.contains(mouseLocation) {
            return false
        }
        if let eventWindow = NSApp.window(withWindowNumber: event.windowNumber),
           eventWindow.frame.contains(mouseLocation) {
            return false
        }
        return true
    }

    private func isMouseInsideStatusBarButton(_ mouseLocation: NSPoint) -> Bool {
        guard let button = statusItem.button,
              let window = button.window else {
            return false
        }
        let rectInWindow = button.convert(button.bounds, to: nil)
        let rectOnScreen = window.convertToScreen(rectInWindow)
        return rectOnScreen.contains(mouseLocation)
    }

    // MARK: - Authorization Alert

    private func presentNoAuthorizationAlert() {
        let alert = NSAlert()
        alert.messageText = "Reminders access is not enabled for Reminders MenuBar"
        alert.informativeText =
            "Reminders MenuBar needs access to your Apple Reminders to view and edit lists.\n"
            + "Enable access in System Settings → Privacy & Security → Reminders."
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Quit").hasDestructiveAction = true

        NSApp.activate()
        switch alert.runModal() {
        case .alertSecondButtonReturn:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
                NSWorkspace.shared.open(url)
            }
        case .alertThirdButtonReturn:
            NSApp.terminate(nil)
        default:
            break
        }
    }
}
