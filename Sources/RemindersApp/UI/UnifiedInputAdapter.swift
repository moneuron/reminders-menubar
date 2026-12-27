import AppKit
import Foundation
import RemindersCore

public enum UIHighlightKind: Equatable, Sendable {
    case date
    case list(RGBAColor)
    case tag
    case priority
    case flagged
    case urgent
    case recurrence

    public var nsColor: NSColor {
        switch self {
        case .date: .systemBlue
        case .list(let rgba): rgba.nsColor
        case .tag: .systemPurple
        case .priority: .systemRed
        case .flagged: .systemOrange
        case .urgent: .systemPurple
        case .recurrence: .systemTeal
        }
    }
}

public struct UIHighlightSpan: Equatable, Sendable {
    public let range: NSRange
    public let kind: UIHighlightKind

    public init(range: NSRange, kind: UIHighlightKind) {
        self.range = range
        self.kind = kind
    }
}

public struct UIAutocompleteSuggestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let displayTitle: String
    public let subtitle: String?
    public let listColor: RGBAColor?
    public let isTag: Bool
    public let insertToken: String
    public let replacementRange: NSRange

    public init(
        id: String,
        displayTitle: String,
        subtitle: String? = nil,
        listColor: RGBAColor? = nil,
        isTag: Bool = false,
        insertToken: String,
        replacementRange: NSRange
    ) {
        self.id = id
        self.displayTitle = displayTitle
        self.subtitle = subtitle
        self.listColor = listColor
        self.isTag = isTag
        self.insertToken = insertToken
        self.replacementRange = replacementRange
    }
}

public struct UIParsedDraft: Equatable, Sendable {
    public let rawText: String
    public let cleanTitle: String
    public let dueDate: Date?
    public let hasTime: Bool
    public let listId: String?
    public let priority: ReminderPriority
    public let isFlagged: Bool
    public let isUrgent: Bool
    public let tags: [ReminderTag]
    public let recurrence: ReminderRecurrence
    public let highlightSpans: [UIHighlightSpan]

    public var canCreate: Bool {
        !cleanTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public init(
        rawText: String = "",
        cleanTitle: String = "",
        dueDate: Date? = nil,
        hasTime: Bool = false,
        listId: String? = nil,
        priority: ReminderPriority = .none,
        isFlagged: Bool = false,
        isUrgent: Bool = false,
        tags: [ReminderTag] = [],
        recurrence: ReminderRecurrence = .none,
        highlightSpans: [UIHighlightSpan] = []
    ) {
        self.rawText = rawText
        self.cleanTitle = cleanTitle
        self.dueDate = dueDate
        self.hasTime = hasTime
        self.listId = listId
        self.priority = priority
        self.isFlagged = isFlagged
        self.isUrgent = isUrgent
        self.tags = tags
        self.recurrence = recurrence
        self.highlightSpans = highlightSpans
    }

    public func toReminderDraft(fallbackCalendarId: String?) -> ReminderDraft? {
        let trimmed = cleanTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let calendarId = listId ?? fallbackCalendarId else {
            return nil
        }
        return ReminderDraft(
            title: trimmed,
            notes: nil,
            calendarId: calendarId,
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

/// Pluggable adapter connecting `PopoverRootView` to `ReminderInputParser` + `ReminderSearchIndex`.
public struct UnifiedInputHandler: Sendable {
    public var parse: @Sendable (
        _ rawText: String,
        _ lists: [ListDescriptor],
        _ knownTags: [ReminderTag],
        _ defaultListId: String?
    ) -> UIParsedDraft

    public var autocomplete: @Sendable (
        _ rawText: String,
        _ cursorUTF16: Int,
        _ lists: [ListDescriptor],
        _ knownTags: [ReminderTag]
    ) -> [UIAutocompleteSuggestion]

    public var search: @Sendable (
        _ rawText: String,
        _ parsed: UIParsedDraft,
        _ reminders: [ReminderSnapshot],
        _ lists: [ListDescriptor],
        _ includeCompleted: Bool
    ) -> [ReminderSnapshot]

    public init(
        parse: @escaping @Sendable (String, [ListDescriptor], [ReminderTag], String?) -> UIParsedDraft,
        autocomplete: @escaping @Sendable (String, Int, [ListDescriptor], [ReminderTag]) -> [UIAutocompleteSuggestion],
        search: @escaping @Sendable (String, UIParsedDraft, [ReminderSnapshot], [ListDescriptor], Bool) -> [ReminderSnapshot]
    ) {
        self.parse = parse
        self.autocomplete = autocomplete
        self.search = search
    }

    /// Production handler backed by `RemindersCore/Input`'s `ReminderInputParser` and `ReminderSearchIndex`.
    public static func live(parser: any InputParserProtocol = ReminderInputParser()) -> UnifiedInputHandler {
        let indexCache = CachedSearchIndex()

        return UnifiedInputHandler(
            parse: { rawText, lists, knownTags, defaultListId in
                let context = InputParserContext(
                    now: Date(),
                    calendar: .autoupdatingCurrent,
                    lists: lists,
                    knownTags: knownTags,
                    defaultListId: defaultListId
                )
                let parsed = parser.parse(rawText, context: context)
                return convertParsedDraft(parsed, lists: lists)
            },
            autocomplete: { rawText, cursorUTF16, lists, knownTags in
                let context = InputParserContext(
                    now: Date(),
                    calendar: .autoupdatingCurrent,
                    lists: lists,
                    knownTags: knownTags,
                    defaultListId: nil
                )
                let nsLength = (rawText as NSString).length
                let clamped = min(max(cursorUTF16, 0), nsLength)
                let cursorIndex = Range(NSRange(location: clamped, length: 0), in: rawText)?.lowerBound
                    ?? rawText.endIndex
                let listsById = Dictionary(uniqueKeysWithValues: lists.map { ($0.id, $0) })

                return parser.autocompleteSuggestions(in: rawText, cursor: cursorIndex, context: context)
                    .map { suggestion in
                        let nsRange = NSRange(suggestion.replacementRange, in: rawText)
                        switch suggestion.kind {
                        case .list(let listId):
                            return UIAutocompleteSuggestion(
                                id: suggestion.id,
                                displayTitle: suggestion.displayTitle,
                                subtitle: suggestion.subtitle,
                                listColor: listsById[listId]?.color ?? .defaultBlue,
                                isTag: false,
                                insertToken: suggestion.insertToken,
                                replacementRange: nsRange
                            )
                        case .tag:
                            return UIAutocompleteSuggestion(
                                id: suggestion.id,
                                displayTitle: suggestion.displayTitle,
                                subtitle: suggestion.subtitle,
                                listColor: nil,
                                isTag: true,
                                insertToken: suggestion.insertToken,
                                replacementRange: nsRange
                            )
                        }
                    }
            },
            search: { rawText, parsedUI, reminders, lists, includeCompleted in
                let parsedCore = convertToCoreParsedDraft(parsedUI)
                let query = ReminderSearchQuery.make(
                    rawText: rawText,
                    parsed: parsedCore,
                    includeCompleted: includeCompleted
                )
                guard !query.isEmpty else { return [] }
                let index = indexCache.index(for: reminders, lists: lists)
                return index.search(query).map(\.reminder)
            }
        )
    }

    private static func convertParsedDraft(
        _ parsed: ParsedReminderDraft,
        lists: [ListDescriptor]
    ) -> UIParsedDraft {
        let listsById = Dictionary(uniqueKeysWithValues: lists.map { ($0.id, $0) })
        let uiSpans: [UIHighlightSpan] = parsed.highlightSpans.map { span in
            let nsRange = NSRange(span.range, in: parsed.rawText)
            let uiKind: UIHighlightKind
            switch span.kind {
            case .date:
                uiKind = .date
            case .list(let listId):
                uiKind = .list(listsById[listId]?.color ?? .defaultBlue)
            case .tag:
                uiKind = .tag
            case .priority:
                uiKind = .priority
            case .flagged:
                uiKind = .flagged
            case .urgent:
                uiKind = .urgent
            case .recurrence:
                uiKind = .recurrence
            }
            return UIHighlightSpan(range: nsRange, kind: uiKind)
        }

        return UIParsedDraft(
            rawText: parsed.rawText,
            cleanTitle: parsed.cleanTitle,
            dueDate: parsed.dueDate,
            hasTime: parsed.hasTime,
            listId: parsed.listId,
            priority: parsed.priority,
            isFlagged: parsed.isFlagged,
            isUrgent: parsed.isUrgent,
            tags: parsed.tags,
            recurrence: parsed.recurrence,
            highlightSpans: uiSpans
        )
    }

    private static func convertToCoreParsedDraft(_ ui: UIParsedDraft) -> ParsedReminderDraft {
        let coreSpans: [HighlightSpan] = ui.highlightSpans.compactMap { span in
            guard let stringRange = Range(span.range, in: ui.rawText) else { return nil }
            let coreKind: HighlightKind
            switch span.kind {
            case .date:
                coreKind = .date
            case .list:
                coreKind = .list(listId: ui.listId ?? "")
            case .tag:
                coreKind = .tag
            case .priority:
                coreKind = .priority
            case .flagged:
                coreKind = .flagged
            case .urgent:
                coreKind = .urgent
            case .recurrence:
                coreKind = .recurrence
            }
            return HighlightSpan(range: stringRange, kind: coreKind)
        }

        return ParsedReminderDraft(
            rawText: ui.rawText,
            cleanTitle: ui.cleanTitle,
            dueDate: ui.dueDate,
            hasTime: ui.hasTime,
            listId: ui.listId,
            priority: ui.priority,
            isFlagged: ui.isFlagged,
            isUrgent: ui.isUrgent,
            tags: ui.tags,
            recurrence: ui.recurrence,
            highlightSpans: coreSpans
        )
    }
}

private final class CachedSearchIndex: @unchecked Sendable {
    private let lock = NSLock()
    private var lastReminders: [ReminderSnapshot] = []
    private var lastLists: [ListDescriptor] = []
    private var cached: ReminderSearchIndex?

    func index(for reminders: [ReminderSnapshot], lists: [ListDescriptor]) -> ReminderSearchIndex {
        lock.lock()
        defer { lock.unlock() }
        if let cached, lastReminders == reminders, lastLists == lists {
            return cached
        }
        let built = ReminderSearchIndex(reminders: reminders, lists: lists)
        lastReminders = reminders
        lastLists = lists
        cached = built
        return built
    }
}
