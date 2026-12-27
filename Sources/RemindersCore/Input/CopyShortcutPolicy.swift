import Foundation

/// Policy deciding whether `⌘C` should copy a reminder instead of falling through to standard text copy.
/// Prevents the legacy bug where hovering a reminder hijacked `⌘C` while selecting text in an editor.
public enum CopyShortcutPolicy: Sendable {
    public static func targetReminderIdToCopy(
        selectedReminderId: String?,
        hoveredReminderId: String?,
        hasTextSelection: Bool,
        isInlineEditorTextFocused: Bool
    ) -> String? {
        if hasTextSelection || isInlineEditorTextFocused {
            return nil
        }
        return selectedReminderId ?? hoveredReminderId
    }

    public static func shouldInterceptCopy(
        selectedReminderId: String?,
        hoveredReminderId: String?,
        hasTextSelection: Bool,
        isInlineEditorTextFocused: Bool
    ) -> Bool {
        targetReminderIdToCopy(
            selectedReminderId: selectedReminderId,
            hoveredReminderId: hoveredReminderId,
            hasTextSelection: hasTextSelection,
            isInlineEditorTextFocused: isInlineEditorTextFocused
        ) != nil
    }
}
