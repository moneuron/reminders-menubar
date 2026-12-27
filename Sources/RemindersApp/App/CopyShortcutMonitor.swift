import AppKit
import Foundation
import RemindersCore

/// Handles `⌘C` copying of a selected or hovered reminder using `CopyShortcutPolicy`,
/// yielding whenever text is selected or an inline editor text field is focused (fixes `⌘C` hijack).
@MainActor
public final class CopyShortcutMonitor {
    private nonisolated(unsafe) var localMonitor: Any?

    public var targetReminderId: String?
    public var inputHasTextSelection: Bool = false
    public var isInlineEditorTextFocused: Bool = false
    public var isPopoverKeyWindow: (() -> Bool)?
    public var onCopyReminderId: ((String) -> Void)?

    public init() {}

    public func updateContext(
        targetReminderId: String?,
        inputHasTextSelection: Bool,
        isInlineEditorTextFocused: Bool
    ) {
        self.targetReminderId = targetReminderId
        self.inputHasTextSelection = inputHasTextSelection
        self.isInlineEditorTextFocused = isInlineEditorTextFocused
    }

    public func clearContext() {
        targetReminderId = nil
        inputHasTextSelection = false
        isInlineEditorTextFocused = false
    }

    public func start() {
        stop()
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard flags == .command,
                  event.charactersIgnoringModifiers?.lowercased() == "c" else {
                return event
            }

            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.isPopoverKeyWindow?() == true else { return false }
                let hasSelection = self.inputHasTextSelection || Self.firstResponderHasTextSelection()
                guard let reminderId = CopyShortcutPolicy.targetReminderIdToCopy(
                    selectedReminderId: self.targetReminderId,
                    hoveredReminderId: nil,
                    hasTextSelection: hasSelection,
                    isInlineEditorTextFocused: self.isInlineEditorTextFocused
                ) else {
                    return false
                }
                self.onCopyReminderId?(reminderId)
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
