import AppKit
import Foundation

/// Handles ⌘C copying of a selected or hovered reminder ONLY when no text is selected
/// and no inline editor text field is actively focused (fixes the ⌘C text-copy hijack bug).
@MainActor
public final class CopyShortcutMonitor {
    private nonisolated(unsafe) var localMonitor: Any?

    public var resolveTargetReminderId: (() -> String?)?
    public var isInlineEditorTextFocused: (() -> Bool)?
    public var onCopyReminderId: ((String) -> Void)?

    public init() {}

    public func start() {
        stop()
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard flags == .command,
                  event.charactersIgnoringModifiers?.lowercased() == "c" else {
                return event
            }

            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self else { return false }
                if self.isInlineEditorTextFocused?() == true {
                    return false
                }
                if Self.firstResponderHasTextSelection() {
                    return false
                }
                guard let targetId = self.resolveTargetReminderId?() else {
                    return false
                }
                self.onCopyReminderId?(targetId)
                return true
            }
            return handled ? nil : event
        }
    }

    public func stop() {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
    }

    deinit {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    private static func firstResponderHasTextSelection() -> Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        if let textView = responder as? NSTextView {
            return textView.selectedRange().length > 0
        }
        return false
    }
}
