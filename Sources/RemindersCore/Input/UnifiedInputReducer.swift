import Foundation

public enum UnifiedInputKey: Sendable, Equatable {
    case returnKey
    case escape
    case arrowDown
    case arrowUp
    case tab
    case space
}

public enum UnifiedInputEffect: Sendable, Equatable {
    case none
    case createReminder(ReminderDraft)
    case openReminder(id: String)
    case toggleComplete(id: String)
    case acceptAutocomplete(newText: String, cursorIndex: String.Index)
    case closeInlineEditor
    case closePopover
    case clearInputText
}

public struct UnifiedInputState: Sendable, Equatable {
    public var rawText: String
    public var parsedDraft: ParsedReminderDraft
    public var selectedMatchId: String?
    public var isInlineEditorOpen: Bool
    public var autocompleteSuggestions: [AutocompleteSuggestion]
    public var selectedAutocompleteIndex: Int?
    public var isComposingIME: Bool
    /// Monotonically incremented whenever text is modified programmatically (e.g. cleared after adding
    /// or replaced via autocomplete) so focused AppKit text views apply the update reliably.
    public var programmaticRevision: UInt64

    public init(
        rawText: String = "",
        parsedDraft: ParsedReminderDraft = .empty,
        selectedMatchId: String? = nil,
        isInlineEditorOpen: Bool = false,
        autocompleteSuggestions: [AutocompleteSuggestion] = [],
        selectedAutocompleteIndex: Int? = nil,
        isComposingIME: Bool = false,
        programmaticRevision: UInt64 = 0
    ) {
        self.rawText = rawText
        self.parsedDraft = parsedDraft
        self.selectedMatchId = selectedMatchId
        self.isInlineEditorOpen = isInlineEditorOpen
        self.autocompleteSuggestions = autocompleteSuggestions
        self.selectedAutocompleteIndex = selectedAutocompleteIndex
        self.isComposingIME = isComposingIME
        self.programmaticRevision = programmaticRevision
    }
}

/// Pure keyboard & mouse state machine for the unified add-and-search input field.
/// Invariant: "One field to add and search. Return adds unless a match is selected."
public struct UnifiedInputReducer: Sendable {
    public static func textDidChange(
        state: inout UnifiedInputState,
        newText: String,
        cursor: String.Index?,
        parser: any InputParserProtocol,
        context: InputParserContext
    ) {
        state.rawText = newText
        state.parsedDraft = parser.parse(newText, context: context)
        // Typing always returns to Add mode so Return creates unless the user explicitly selects a match.
        state.selectedMatchId = nil

        if state.isComposingIME {
            state.autocompleteSuggestions = []
            state.selectedAutocompleteIndex = nil
            return
        }

        let effectiveCursor = cursor ?? newText.endIndex
        let suggestions = parser.autocompleteSuggestions(in: newText, cursor: effectiveCursor, context: context)
        state.autocompleteSuggestions = suggestions
        state.selectedAutocompleteIndex = suggestions.isEmpty ? nil : 0
    }

    public static func handleKey(
        state: inout UnifiedInputState,
        key: UnifiedInputKey,
        visibleMatchIds: [String],
        fallbackCalendarId: String?,
        parser: (any InputParserProtocol)? = nil,
        context: InputParserContext? = nil
    ) -> UnifiedInputEffect {
        // Never hijack Return/Escape/Arrows/Tab while IME marked text is active.
        if state.isComposingIME {
            return .none
        }

        // Autocomplete popup takes precedence when open.
        if !state.autocompleteSuggestions.isEmpty {
            switch key {
            case .arrowDown:
                let current = state.selectedAutocompleteIndex ?? -1
                state.selectedAutocompleteIndex = (current + 1) % state.autocompleteSuggestions.count
                return .none
            case .arrowUp:
                let count = state.autocompleteSuggestions.count
                let current = state.selectedAutocompleteIndex ?? 0
                state.selectedAutocompleteIndex = (current - 1 + count) % count
                return .none
            case .returnKey, .tab:
                let idx = state.selectedAutocompleteIndex ?? 0
                return acceptAutocomplete(at: idx, state: &state, parser: parser, context: context)
            case .escape:
                state.autocompleteSuggestions = []
                state.selectedAutocompleteIndex = nil
                return .none
            case .space:
                return .none
            }
        }

        switch key {
        case .arrowDown:
            guard !visibleMatchIds.isEmpty else { return .none }
            if let currentId = state.selectedMatchId,
               let currentIndex = visibleMatchIds.firstIndex(of: currentId) {
                let nextIndex = min(currentIndex + 1, visibleMatchIds.count - 1)
                state.selectedMatchId = visibleMatchIds[nextIndex]
            } else {
                state.selectedMatchId = visibleMatchIds.first
            }
            return .none

        case .arrowUp:
            guard let currentId = state.selectedMatchId else { return .none }
            if let currentIndex = visibleMatchIds.firstIndex(of: currentId), currentIndex > 0 {
                state.selectedMatchId = visibleMatchIds[currentIndex - 1]
            } else {
                // Moving up from the first match returns to Add mode (no match selected).
                state.selectedMatchId = nil
            }
            return .none

        case .returnKey:
            if let selectedId = state.selectedMatchId {
                return .openReminder(id: selectedId)
            }
            guard let draft = state.parsedDraft.toReminderDraft(fallbackCalendarId: fallbackCalendarId) else {
                return .none
            }
            state.rawText = ""
            state.parsedDraft = .empty
            state.selectedMatchId = nil
            state.autocompleteSuggestions = []
            state.selectedAutocompleteIndex = nil
            state.programmaticRevision &+= 1
            return .createReminder(draft)

        case .escape:
            if state.isInlineEditorOpen {
                state.isInlineEditorOpen = false
                return .closeInlineEditor
            }
            if state.selectedMatchId != nil {
                state.selectedMatchId = nil
                return .none
            }
            if !state.rawText.isEmpty {
                state.rawText = ""
                state.parsedDraft = .empty
                state.autocompleteSuggestions = []
                state.selectedAutocompleteIndex = nil
                state.programmaticRevision &+= 1
                return .clearInputText
            }
            return .closePopover

        case .space:
            guard !state.isInlineEditorOpen, let selectedId = state.selectedMatchId else {
                return .none
            }
            return .toggleComplete(id: selectedId)

        case .tab:
            return .none
        }
    }

    /// Accepts the autocomplete suggestion at `index` (shared by keyboard Return/Tab and mouse click).
    public static func acceptAutocomplete(
        at index: Int,
        state: inout UnifiedInputState,
        parser: (any InputParserProtocol)? = nil,
        context: InputParserContext? = nil
    ) -> UnifiedInputEffect {
        guard state.autocompleteSuggestions.indices.contains(index) else {
            return .none
        }

        let suggestion = state.autocompleteSuggestions[index]
        guard suggestion.replacementRange.lowerBound >= state.rawText.startIndex,
              suggestion.replacementRange.upperBound <= state.rawText.endIndex else {
            state.autocompleteSuggestions = []
            state.selectedAutocompleteIndex = nil
            return .none
        }

        var updatedText = state.rawText
        let needsTrailingSpace: Bool
        if suggestion.replacementRange.upperBound == updatedText.endIndex {
            needsTrailingSpace = true
        } else {
            needsTrailingSpace = !updatedText[suggestion.replacementRange.upperBound].isWhitespace
        }

        let insertion = needsTrailingSpace ? suggestion.insertToken + " " : suggestion.insertToken
        let prefixCount = updatedText.distance(from: updatedText.startIndex, to: suggestion.replacementRange.lowerBound)
        updatedText.replaceSubrange(suggestion.replacementRange, with: insertion)

        let newCursorOffset = prefixCount + insertion.count
        let newCursorIndex = updatedText.index(updatedText.startIndex, offsetBy: newCursorOffset)

        state.rawText = updatedText
        state.autocompleteSuggestions = []
        state.selectedAutocompleteIndex = nil
        state.selectedMatchId = nil
        state.programmaticRevision &+= 1

        if let parser, let context {
            state.parsedDraft = parser.parse(updatedText, context: context)
        }

        return .acceptAutocomplete(newText: updatedText, cursorIndex: newCursorIndex)
    }

    public static func selectMatch(state: inout UnifiedInputState, id: String?) {
        state.selectedMatchId = id
    }

    public static func visibleMatchesDidChange(state: inout UnifiedInputState, visibleMatchIds: [String]) {
        if let selectedId = state.selectedMatchId, !visibleMatchIds.contains(selectedId) {
            state.selectedMatchId = nil
        }
    }

    public static func clearInput(state: inout UnifiedInputState) -> UnifiedInputEffect {
        state.rawText = ""
        state.parsedDraft = .empty
        state.selectedMatchId = nil
        state.autocompleteSuggestions = []
        state.selectedAutocompleteIndex = nil
        state.programmaticRevision &+= 1
        return .clearInputText
    }
}
