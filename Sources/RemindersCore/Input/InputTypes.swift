import Foundation

public enum HighlightKind: Sendable, Equatable, Hashable {
    case date
    case list(listId: String)
    case tag
    case priority
    case flagged
    case urgent
    case recurrence
}

public struct HighlightSpan: Sendable, Equatable, Hashable {
    public let range: Range<String.Index>
    public let kind: HighlightKind

    public init(range: Range<String.Index>, kind: HighlightKind) {
        self.range = range
        self.kind = kind
    }
}

public struct InputParserContext: Sendable, Equatable {
    public let now: Date
    public let calendar: Calendar
    public let lists: [ListDescriptor]
    public let knownTags: [ReminderTag]
    public let defaultListId: String?
    public let autoSuggestToday: Bool

    public init(
        now: Date = Date(),
        calendar: Calendar = .current,
        lists: [ListDescriptor] = [],
        knownTags: [ReminderTag] = [],
        defaultListId: String? = nil,
        autoSuggestToday: Bool = false
    ) {
        self.now = now
        self.calendar = calendar
        self.lists = lists
        self.knownTags = knownTags
        self.defaultListId = defaultListId
        self.autoSuggestToday = autoSuggestToday
    }
}

public struct ParsedReminderDraft: Sendable, Equatable {
    public let rawText: String
    public let cleanTitle: String
    public let dueDate: Date?
    public let hasTime: Bool
    public let isAutoSuggestedDate: Bool
    public let listId: String?
    public let priority: ReminderPriority
    public let isFlagged: Bool
    public let isUrgent: Bool
    public let tags: [ReminderTag]
    public let recurrence: ReminderRecurrence
    public let highlightSpans: [HighlightSpan]

    public static let empty = ParsedReminderDraft(
        rawText: "",
        cleanTitle: "",
        dueDate: nil,
        hasTime: false,
        isAutoSuggestedDate: false,
        listId: nil,
        priority: .none,
        isFlagged: false,
        isUrgent: false,
        tags: [],
        recurrence: .none,
        highlightSpans: []
    )

    public init(
        rawText: String,
        cleanTitle: String,
        dueDate: Date? = nil,
        hasTime: Bool = false,
        isAutoSuggestedDate: Bool = false,
        listId: String? = nil,
        priority: ReminderPriority = .none,
        isFlagged: Bool = false,
        isUrgent: Bool = false,
        tags: [ReminderTag] = [],
        recurrence: ReminderRecurrence = .none,
        highlightSpans: [HighlightSpan] = []
    ) {
        self.rawText = rawText
        self.cleanTitle = cleanTitle
        self.dueDate = dueDate
        self.hasTime = hasTime
        self.isAutoSuggestedDate = isAutoSuggestedDate
        self.listId = listId
        self.priority = priority
        self.isFlagged = isFlagged
        self.isUrgent = isUrgent
        self.tags = tags
        self.recurrence = recurrence
        self.highlightSpans = highlightSpans
    }

    public var canCreate: Bool {
        !cleanTitle.isEmpty
    }

    public func toReminderDraft(fallbackCalendarId: String?) -> ReminderDraft? {
        guard canCreate, let resolvedCalendarId = listId ?? fallbackCalendarId else {
            return nil
        }

        return ReminderDraft(
            title: cleanTitle,
            notes: nil,
            calendarId: resolvedCalendarId,
            dueDate: dueDate,
            hasTime: hasTime,
            priority: priority,
            isFlagged: isFlagged,
            isUrgent: isUrgent,
            tags: tags,
            recurrence: recurrence
        )
    }
}

public enum AutocompleteKind: Sendable, Equatable, Hashable {
    case list(listId: String)
    case tag(ReminderTag)
}

public struct AutocompleteSuggestion: Sendable, Equatable, Identifiable {
    public let id: String
    public let kind: AutocompleteKind
    public let displayTitle: String
    public let subtitle: String?
    public let insertToken: String
    public let replacementRange: Range<String.Index>

    public init(
        id: String,
        kind: AutocompleteKind,
        displayTitle: String,
        subtitle: String? = nil,
        insertToken: String,
        replacementRange: Range<String.Index>
    ) {
        self.id = id
        self.kind = kind
        self.displayTitle = displayTitle
        self.subtitle = subtitle
        self.insertToken = insertToken
        self.replacementRange = replacementRange
    }
}

public protocol InputParserProtocol: Sendable {
    func parse(_ rawText: String, context: InputParserContext) -> ParsedReminderDraft
    func autocompleteSuggestions(
        in rawText: String,
        cursor: String.Index,
        context: InputParserContext
    ) -> [AutocompleteSuggestion]
}

public enum InputTextNormalizer: Sendable {
    /// Locale-independent case, diacritic, and width folding for matching & search.
    public static func fold(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// Normalizes a list or source title into a hyphenated slug for `@list`/`/list` matching.
    public static func slug(_ text: String) -> String {
        let folded = fold(text)
        var result = ""
        var previousWasDash = false

        for scalar in folded.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) || scalar == "_" {
                result.unicodeScalars.append(scalar)
                previousWasDash = false
            } else if CharacterSet.whitespacesAndNewlines.contains(scalar) || scalar == "-" {
                if !result.isEmpty && !previousWasDash {
                    result.append("-")
                    previousWasDash = true
                }
            }
        }

        while result.last == "-" {
            result.removeLast()
        }
        return result
    }

    /// Splits a string into tokens along any Unicode whitespace, preserving exact string ranges.
    public static func whitespaceTokens(in text: String) -> [(substring: Substring, range: Range<String.Index>)] {
        var tokens: [(Substring, Range<String.Index>)] = []
        var index = text.startIndex

        while index < text.endIndex {
            while index < text.endIndex && text[index].isWhitespace {
                index = text.index(after: index)
            }
            guard index < text.endIndex else { break }

            let start = index
            while index < text.endIndex && !text[index].isWhitespace {
                index = text.index(after: index)
            }
            let range = start..<index
            tokens.append((text[range], range))
        }

        return tokens
    }
}
