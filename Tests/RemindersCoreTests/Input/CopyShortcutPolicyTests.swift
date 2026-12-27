import Testing
@testable import RemindersCore

@Suite("CopyShortcutPolicy")
struct CopyShortcutPolicyTests {
    @Test("Never hijacks Cmd+C when text is selected")
    func yieldsWhenTextSelected() {
        let target = CopyShortcutPolicy.targetReminderIdToCopy(
            selectedReminderId: "r1",
            hoveredReminderId: "r2",
            hasTextSelection: true,
            isInlineEditorTextFocused: false
        )
        #expect(target == nil)
        #expect(
            CopyShortcutPolicy.shouldInterceptCopy(
                selectedReminderId: "r1",
                hoveredReminderId: "r2",
                hasTextSelection: true,
                isInlineEditorTextFocused: false
            ) == false
        )
    }

    @Test("Never hijacks Cmd+C when inline editor text field is focused")
    func yieldsWhenInlineEditorFocused() {
        let target = CopyShortcutPolicy.targetReminderIdToCopy(
            selectedReminderId: "r1",
            hoveredReminderId: "r2",
            hasTextSelection: false,
            isInlineEditorTextFocused: true
        )
        #expect(target == nil)
    }

    @Test("Prefers selected reminder over hovered reminder, and falls back to hovered")
    func targetSelectionPriority() {
        #expect(
            CopyShortcutPolicy.targetReminderIdToCopy(
                selectedReminderId: "r-selected",
                hoveredReminderId: "r-hovered",
                hasTextSelection: false,
                isInlineEditorTextFocused: false
            ) == "r-selected"
        )

        #expect(
            CopyShortcutPolicy.targetReminderIdToCopy(
                selectedReminderId: nil,
                hoveredReminderId: "r-hovered",
                hasTextSelection: false,
                isInlineEditorTextFocused: false
            ) == "r-hovered"
        )

        #expect(
            CopyShortcutPolicy.targetReminderIdToCopy(
                selectedReminderId: nil,
                hoveredReminderId: nil,
                hasTextSelection: false,
                isInlineEditorTextFocused: false
            ) == nil
        )
    }
}
