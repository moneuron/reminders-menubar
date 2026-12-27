import Foundation
import Testing
@testable import RemindersCore

@Suite("UnifiedInputReducer")
struct UnifiedInputReducerTests {
    private let parser = ReminderInputParser()

    private var context: InputParserContext {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = cal.date(from: DateComponents(year: 2026, month: 3, day: 11, hour: 10, minute: 0))!
        return InputParserContext(
            now: now,
            calendar: cal,
            lists: [
                ListDescriptor(id: "list-default", title: "Reminders", isDefault: true),
                ListDescriptor(id: "list-work", title: "Work", sourceTitle: "iCloud"),
                ListDescriptor(id: "list-work-ex", title: "Work", sourceTitle: "Exchange"),
            ],
            knownTags: [ReminderTag("errands"), ReminderTag("email")],
            defaultListId: "list-default"
        )
    }

    @Test("Return adds reminder when no match is selected, clears input, and bumps programmaticRevision")
    func returnAddsWhenNoMatchSelected() {
        var state = UnifiedInputState()
        UnifiedInputReducer.textDidChange(
            state: &state,
            newText: "Buy milk tomorrow !!",
            cursor: nil,
            parser: parser,
            context: context
        )

        #expect(state.selectedMatchId == nil)
        #expect(state.programmaticRevision == 0)

        let effect = UnifiedInputReducer.handleKey(
            state: &state,
            key: .returnKey,
            visibleMatchIds: ["m1", "m2"],
            fallbackCalendarId: "list-default"
        )

        guard case .createReminder(let draft) = effect else {
            Issue.record("Expected .createReminder, got \(effect)")
            return
        }
        #expect(draft.title == "Buy milk")
        #expect(draft.calendarId == "list-default")
        #expect(draft.priority == .medium)
        #expect(state.rawText == "")
        #expect(state.parsedDraft == .empty)
        #expect(state.programmaticRevision == 1)
    }

    @Test("Return opens selected match after Down arrow, and Up from first row returns to Add mode")
    func arrowNavigationAndSelection() {
        var state = UnifiedInputState()
        UnifiedInputReducer.textDidChange(
            state: &state,
            newText: "milk",
            cursor: nil,
            parser: parser,
            context: context
        )

        let visible = ["r1", "r2"]

        // Down -> selects first match
        _ = UnifiedInputReducer.handleKey(state: &state, key: .arrowDown, visibleMatchIds: visible, fallbackCalendarId: "list-default")
        #expect(state.selectedMatchId == "r1")

        // Down -> selects second match
        _ = UnifiedInputReducer.handleKey(state: &state, key: .arrowDown, visibleMatchIds: visible, fallbackCalendarId: "list-default")
        #expect(state.selectedMatchId == "r2")

        // Return -> opens r2 instead of adding
        let openEffect = UnifiedInputReducer.handleKey(state: &state, key: .returnKey, visibleMatchIds: visible, fallbackCalendarId: "list-default")
        #expect(openEffect == .openReminder(id: "r2"))
        #expect(state.rawText == "milk")

        // Up -> r1, then Up again -> nil (back to Add mode)
        _ = UnifiedInputReducer.handleKey(state: &state, key: .arrowUp, visibleMatchIds: visible, fallbackCalendarId: "list-default")
        #expect(state.selectedMatchId == "r1")
        _ = UnifiedInputReducer.handleKey(state: &state, key: .arrowUp, visibleMatchIds: visible, fallbackCalendarId: "list-default")
        #expect(state.selectedMatchId == nil)

        // Typing resets selection back to Add mode
        UnifiedInputReducer.selectMatch(state: &state, id: "r1")
        UnifiedInputReducer.textDidChange(state: &state, newText: "milk!", cursor: nil, parser: parser, context: context)
        #expect(state.selectedMatchId == nil)
    }

    @Test("Token-only or empty input never creates a blank reminder")
    func emptyOrTokenOnlyIsNoOp() {
        var state = UnifiedInputState()
        let emptyEffect = UnifiedInputReducer.handleKey(state: &state, key: .returnKey, visibleMatchIds: [], fallbackCalendarId: "list-default")
        #expect(emptyEffect == .none)

        UnifiedInputReducer.textDidChange(state: &state, newText: "#errands @work-icloud", cursor: nil, parser: parser, context: context)
        #expect(state.parsedDraft.canCreate == false)

        let tokenOnlyEffect = UnifiedInputReducer.handleKey(state: &state, key: .returnKey, visibleMatchIds: [], fallbackCalendarId: "list-default")
        #expect(tokenOnlyEffect == .none)
    }

    @Test("Autocomplete intercepts Return, Tab, Arrows, Escape, and supports mouse click acceptance")
    func autocompleteFlow() {
        var state = UnifiedInputState()
        let input = "Send report @wo"
        UnifiedInputReducer.textDidChange(
            state: &state,
            newText: input,
            cursor: input.endIndex,
            parser: parser,
            context: context
        )

        #expect(state.autocompleteSuggestions.count == 2)
        #expect(state.selectedAutocompleteIndex == 0)

        // Down cycles to second suggestion (@work-exchange)
        _ = UnifiedInputReducer.handleKey(state: &state, key: .arrowDown, visibleMatchIds: ["r1"], fallbackCalendarId: "list-default")
        #expect(state.selectedAutocompleteIndex == 1)

        // Return accepts autocomplete instead of submitting!
        let acceptEffect = UnifiedInputReducer.handleKey(
            state: &state,
            key: .returnKey,
            visibleMatchIds: ["r1"],
            fallbackCalendarId: "list-default",
            parser: parser,
            context: context
        )

        guard case .acceptAutocomplete(let newText, let cursorIdx) = acceptEffect else {
            Issue.record("Expected .acceptAutocomplete, got \(acceptEffect)")
            return
        }
        #expect(newText == "Send report @work-exchange ")
        #expect(cursorIdx == newText.endIndex)
        #expect(state.autocompleteSuggestions.isEmpty)
        #expect(state.parsedDraft.listId == "list-work-ex")
        #expect(state.programmaticRevision == 1)

        // Mouse-click helper uses identical path
        let tagInput = "Call #er"
        UnifiedInputReducer.textDidChange(state: &state, newText: tagInput, cursor: tagInput.endIndex, parser: parser, context: context)
        #expect(state.autocompleteSuggestions.count == 1)

        let clickEffect = UnifiedInputReducer.acceptAutocomplete(at: 0, state: &state, parser: parser, context: context)
        guard case .acceptAutocomplete(let clickedText, _) = clickEffect else {
            Issue.record("Expected .acceptAutocomplete from mouse click, got \(clickEffect)")
            return
        }
        #expect(clickedText == "Call #errands ")
        #expect(state.parsedDraft.tags == [ReminderTag("errands")])
    }

    @Test("Escape follows exact hierarchy: autocomplete -> inline editor -> selection -> input text -> popover")
    func escapeCascade() {
        var state = UnifiedInputState()
        let input = "Call #er"
        UnifiedInputReducer.textDidChange(state: &state, newText: input, cursor: input.endIndex, parser: parser, context: context)
        state.isInlineEditorOpen = true
        state.selectedMatchId = "r1"

        // 1. Dismiss autocomplete
        #expect(UnifiedInputReducer.handleKey(state: &state, key: .escape, visibleMatchIds: ["r1"], fallbackCalendarId: "list-default") == .none)
        #expect(state.autocompleteSuggestions.isEmpty)
        #expect(state.isInlineEditorOpen == true)

        // 2. Close inline editor
        #expect(UnifiedInputReducer.handleKey(state: &state, key: .escape, visibleMatchIds: ["r1"], fallbackCalendarId: "list-default") == .closeInlineEditor)
        #expect(state.isInlineEditorOpen == false)
        #expect(state.selectedMatchId == "r1")

        // 3. Clear match selection
        #expect(UnifiedInputReducer.handleKey(state: &state, key: .escape, visibleMatchIds: ["r1"], fallbackCalendarId: "list-default") == .none)
        #expect(state.selectedMatchId == nil)
        #expect(state.rawText == input)

        // 4. Clear input text
        #expect(UnifiedInputReducer.handleKey(state: &state, key: .escape, visibleMatchIds: [], fallbackCalendarId: "list-default") == .clearInputText)
        #expect(state.rawText == "")

        // 5. Close popover
        #expect(UnifiedInputReducer.handleKey(state: &state, key: .escape, visibleMatchIds: [], fallbackCalendarId: "list-default") == .closePopover)
    }

    @Test("IME composition prevents key interception")
    func imeSafety() {
        var state = UnifiedInputState()
        state.isComposingIME = true
        UnifiedInputReducer.textDidChange(state: &state, newText: "nihon", cursor: nil, parser: parser, context: context)

        #expect(state.autocompleteSuggestions.isEmpty)
        for key in [UnifiedInputKey.returnKey, .escape, .arrowDown, .arrowUp, .tab, .space] {
            let effect = UnifiedInputReducer.handleKey(
                state: &state,
                key: key,
                visibleMatchIds: ["r1"],
                fallbackCalendarId: "list-default"
            )
            #expect(effect == .none)
        }
        #expect(state.rawText == "nihon")
        #expect(state.selectedMatchId == nil)
    }

    @Test("Space completes selected match only when inline editor and autocomplete are closed")
    func spaceCompletesSelectedMatchOnly() {
        var state = UnifiedInputState()

        // No row selected -> Space is a no-op (types normally in input)
        let noSelectionEffect = UnifiedInputReducer.handleKey(
            state: &state,
            key: .space,
            visibleMatchIds: ["r1", "r2"],
            fallbackCalendarId: "list-default"
        )
        #expect(noSelectionEffect == .none)

        // Arrow down selects r1 -> Space emits .toggleComplete(id: "r1")
        _ = UnifiedInputReducer.handleKey(
            state: &state,
            key: .arrowDown,
            visibleMatchIds: ["r1", "r2"],
            fallbackCalendarId: "list-default"
        )
        #expect(state.selectedMatchId == "r1")
        let completeEffect = UnifiedInputReducer.handleKey(
            state: &state,
            key: .space,
            visibleMatchIds: ["r1", "r2"],
            fallbackCalendarId: "list-default"
        )
        #expect(completeEffect == .toggleComplete(id: "r1"))

        // While inline editor is open -> Space is a no-op (types normally in editor)
        state.isInlineEditorOpen = true
        let editorOpenEffect = UnifiedInputReducer.handleKey(
            state: &state,
            key: .space,
            visibleMatchIds: ["r1", "r2"],
            fallbackCalendarId: "list-default"
        )
        #expect(editorOpenEffect == .none)
    }

    @Test("visibleMatchesDidChange clears selection if selected ID disappears")
    func staleSelectionCleared() {
        var state = UnifiedInputState(selectedMatchId: "r2")
        UnifiedInputReducer.visibleMatchesDidChange(state: &state, visibleMatchIds: ["r1", "r3"])
        #expect(state.selectedMatchId == nil)
    }
}
