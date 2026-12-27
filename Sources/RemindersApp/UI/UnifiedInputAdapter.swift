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
    public let isAutoSuggestedDate: Bool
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

    public var hasParsedMetadata: Bool {
        dueDate != nil || listId != nil || priority != .none || isFlagged || isUrgent || !tags.isEmpty || recurrence != .none
    }

    public init(
        rawText: String = "",
        cleanTitle: String = "",
        dueDate: Date? = nil,
        hasTime: Bool = false,
        isAutoSuggestedDate: Bool = false,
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
        self.isAutoSuggestedDate = isAutoSuggestedDate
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

/// Pluggable adapter connecting `PopoverRootView` to either the lightweight sample engine
/// (during Step 5 UI development) or `RemindersCore/Input`'s `ReminderInputParser` + `ReminderSearchIndex`
/// in Step 6 without changing any SwiftUI view code.
public struct UnifiedInputHandler: Sendable {
    public var parse: @Sendable (
        _ rawText: String,
        _ lists: [ListDescriptor],
        _ knownTags: [ReminderTag],
        _ defaultListId: String?,
        _ autoSuggestToday: Bool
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
        parse: @escaping @Sendable (String, [ListDescriptor], [ReminderTag], String?, Bool) -> UIParsedDraft,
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
            parse: { rawText, lists, knownTags, defaultListId, autoSuggestToday in
                let context = InputParserContext(
                    now: Date(),
                    calendar: .autoupdatingCurrent,
                    lists: lists,
                    knownTags: knownTags,
                    defaultListId: defaultListId,
                    autoSuggestToday: autoSuggestToday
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
                    defaultListId: nil,
                    autoSuggestToday: false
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
            isAutoSuggestedDate: parsed.isAutoSuggestedDate,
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
            isAutoSuggestedDate: ui.isAutoSuggestedDate,
            listId: ui.listId,
            priority: ui.priority,
            isFlagged: ui.isFlagged,
            isUrgent: ui.isUrgent,
            tags: ui.tags,
            recurrence: ui.recurrence,
            highlightSpans: coreSpans
        )
    }

    /// Lightweight pure-Swift fallback parser/autocomplete/accent-insensitive search for Step 5 sample previews.
    public static let sampleDefault = UnifiedInputHandler(
        parse: { rawText, lists, _, defaultListId, autoSuggestToday in
            SampleInputEngine.parse(
                rawText,
                lists: lists,
                defaultListId: defaultListId,
                autoSuggestToday: autoSuggestToday
            )
        },
        autocomplete: { rawText, cursorUTF16, lists, knownTags in
            SampleInputEngine.autocomplete(
                rawText,
                cursorUTF16: cursorUTF16,
                lists: lists,
                knownTags: knownTags
            )
        },
        search: { rawText, parsed, reminders, lists, includeCompleted in
            SampleInputEngine.search(
                rawText: rawText,
                parsed: parsed,
                reminders: reminders,
                lists: lists,
                includeCompleted: includeCompleted
            )
        }
    )
}

private enum SampleInputEngine {
    static func parse(
        _ rawText: String,
        lists: [ListDescriptor],
        defaultListId: String?,
        autoSuggestToday: Bool
    ) -> UIParsedDraft {
        guard !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return UIParsedDraft(rawText: rawText, cleanTitle: "")
        }

        let writableLists = lists.filter(\.allowsContentModifications)
        let disambiguator = ListDisambiguator(lists: writableLists)
        var spans: [UIHighlightSpan] = []
        var keptTokens: [String] = []
        var dueDate: Date?
        var hasTime = false
        var listId: String?
        var priority: ReminderPriority = .none
        var isFlagged = false
        var isUrgent = false
        var tags: [ReminderTag] = []
        var recurrence: ReminderRecurrence = .none

        let nsText = rawText as NSString
        var index = 0
        let length = nsText.length
        let calendar = Calendar.autoupdatingCurrent
        let now = Date()

        while index < length {
            while index < length, let scalar = UnicodeScalar(nsText.character(at: index)), CharacterSet.whitespacesAndNewlines.contains(scalar) {
                index += 1
            }
            if index >= length { break }
            let start = index
            while index < length, let scalar = UnicodeScalar(nsText.character(at: index)), !CharacterSet.whitespacesAndNewlines.contains(scalar) {
                index += 1
            }
            let range = NSRange(location: start, length: index - start)
            let token = nsText.substring(with: range)
            let lower = token.lowercased()

            if lower == "!" {
                priority = .low
                spans.append(UIHighlightSpan(range: range, kind: .priority))
            } else if lower == "!!" {
                priority = .medium
                spans.append(UIHighlightSpan(range: range, kind: .priority))
            } else if lower == "!!!" {
                priority = .high
                spans.append(UIHighlightSpan(range: range, kind: .priority))
            } else if lower == "!f" {
                isFlagged = true
                spans.append(UIHighlightSpan(range: range, kind: .flagged))
            } else if lower == "!u" {
                isUrgent = true
                spans.append(UIHighlightSpan(range: range, kind: .urgent))
            } else if token.hasPrefix("#"), token.count > 1 {
                let cleaned = String(token.dropFirst()).trimmingCharacters(in: CharacterSet.punctuationCharacters)
                if !cleaned.isEmpty {
                    let tag = ReminderTag(cleaned)
                    if !tags.contains(tag) { tags.append(tag) }
                    let tagLen = 1 + (cleaned as NSString).length
                    spans.append(UIHighlightSpan(range: NSRange(location: start, length: tagLen), kind: .tag))
                } else {
                    keptTokens.append(token)
                }
            } else if (token.hasPrefix("@") || token.hasPrefix("/")), token.count > 1 {
                let querySlug = String(token.dropFirst()).lowercased()
                if let matched = matchList(slug: querySlug, in: writableLists, disambiguator: disambiguator) {
                    listId = matched.id
                    spans.append(UIHighlightSpan(range: range, kind: .list(matched.color)))
                } else {
                    keptTokens.append(token)
                }
            } else if lower == "today" {
                dueDate = calendar.startOfDay(for: now)
                spans.append(UIHighlightSpan(range: range, kind: .date))
            } else if lower == "tomorrow" {
                dueDate = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
                spans.append(UIHighlightSpan(range: range, kind: .date))
            } else if lower == "daily" {
                recurrence = .daily
                spans.append(UIHighlightSpan(range: range, kind: .recurrence))
            } else if lower == "weekly" {
                recurrence = .weekly
                spans.append(UIHighlightSpan(range: range, kind: .recurrence))
            } else {
                keptTokens.append(token)
            }
        }

        var isAutoSuggested = false
        if dueDate == nil && autoSuggestToday && !keptTokens.isEmpty {
            dueDate = calendar.startOfDay(for: now)
            isAutoSuggested = true
        }
        if isUrgent && !hasTime {
            let base = dueDate ?? now
            dueDate = ReminderDateFormatter.nextExactHour(from: base, calendar: calendar)
            hasTime = true
        }

        let cleanTitle = keptTokens.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return UIParsedDraft(
            rawText: rawText,
            cleanTitle: cleanTitle,
            dueDate: dueDate,
            hasTime: hasTime,
            isAutoSuggestedDate: isAutoSuggested,
            listId: listId ?? (listId == nil ? nil : defaultListId),
            priority: priority,
            isFlagged: isFlagged,
            isUrgent: isUrgent,
            tags: tags,
            recurrence: recurrence,
            highlightSpans: spans
        )
    }

    static func autocomplete(
        _ rawText: String,
        cursorUTF16: Int,
        lists: [ListDescriptor],
        knownTags: [ReminderTag]
    ) -> [UIAutocompleteSuggestion] {
        let nsText = rawText as NSString
        let clampedCursor = min(max(cursorUTF16, 0), nsText.length)
        var tokenStart = clampedCursor
        while tokenStart > 0 {
            let ch = nsText.character(at: tokenStart - 1)
            if let scalar = UnicodeScalar(ch), CharacterSet.whitespacesAndNewlines.contains(scalar) {
                break
            }
            tokenStart -= 1
        }
        guard tokenStart < clampedCursor else { return [] }
        let range = NSRange(location: tokenStart, length: clampedCursor - tokenStart)
        let word = nsText.substring(with: range)
        guard let prefix = word.first else { return [] }
        let partial = String(word.dropFirst()).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)

        if prefix == "@" || prefix == "/" {
            let writable = lists.filter(\.allowsContentModifications)
            let disambiguator = ListDisambiguator(lists: writable)
            return writable.compactMap { list -> UIAutocompleteSuggestion? in
                let foldedTitle = list.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                let foldedSource = (list.sourceTitle ?? "").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                let slug = slugFor(list, includeSource: disambiguator.needsSourceDisambiguation(for: list))
                guard partial.isEmpty || foldedTitle.contains(partial) || foldedSource.contains(partial) || slug.contains(partial) else {
                    return nil
                }
                return UIAutocompleteSuggestion(
                    id: "list-\(list.id)",
                    displayTitle: list.title,
                    subtitle: disambiguator.needsSourceDisambiguation(for: list) ? list.sourceTitle : nil,
                    listColor: list.color,
                    isTag: false,
                    insertToken: "\(prefix)\(slug)",
                    replacementRange: range
                )
            }
        }

        if prefix == "#" {
            return knownTags.compactMap { tag -> UIAutocompleteSuggestion? in
                let folded = tag.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                guard partial.isEmpty || folded.contains(partial) else { return nil }
                return UIAutocompleteSuggestion(
                    id: "tag-\(tag.id)",
                    displayTitle: "#\(tag.name)",
                    subtitle: nil,
                    listColor: nil,
                    isTag: true,
                    insertToken: "#\(tag.name)",
                    replacementRange: range
                )
            }
        }

        return []
    }

    static func search(
        rawText: String,
        parsed: UIParsedDraft,
        reminders: [ReminderSnapshot],
        lists: [ListDescriptor],
        includeCompleted: Bool
    ) -> [ReminderSnapshot] {
        let listsById = Dictionary(uniqueKeysWithValues: lists.map { ($0.id, $0) })
        let flat = flatten(reminders: reminders)
        let foldedTerms = parsed.cleanTitle
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)

        return flat.filter { reminder in
            if !includeCompleted && reminder.isCompleted { return false }
            if let listId = parsed.listId, reminder.calendarId != listId { return false }
            if !parsed.tags.isEmpty {
                let reminderTagIds = Set(reminder.tags.map(\.id))
                if !parsed.tags.allSatisfy({ reminderTagIds.contains($0.id) }) { return false }
            }
            guard !foldedTerms.isEmpty else {
                return parsed.listId != nil || !parsed.tags.isEmpty
            }

            let haystack = [
                reminder.title,
                reminder.notes ?? "",
                listsById[reminder.calendarId]?.title ?? "",
                reminder.tags.map(\.name).joined(separator: " "),
                reminder.externalLinks.map(\.url.absoluteString).joined(separator: " ")
            ]
            .joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)

            return foldedTerms.allSatisfy { haystack.contains($0) }
        }
    }

    private static func flatten(reminders: [ReminderSnapshot]) -> [ReminderSnapshot] {
        var result: [ReminderSnapshot] = []
        var seen = Set<String>()
        func visit(_ items: [ReminderSnapshot]) {
            for item in items {
                if seen.insert(item.id).inserted {
                    result.append(item)
                }
                if !item.subtasks.isEmpty {
                    visit(item.subtasks)
                }
            }
        }
        visit(reminders)
        return result
    }

    private static func slugFor(_ list: ListDescriptor, includeSource: Bool) -> String {
        let base = list.title.lowercased().replacingOccurrences(of: " ", with: "-")
        if includeSource, let source = list.sourceTitle, !source.isEmpty {
            let sourceSlug = source.lowercased().replacingOccurrences(of: " ", with: "-")
            return "\(base)-\(sourceSlug)"
        }
        return base
    }

    private static func matchList(
        slug: String,
        in lists: [ListDescriptor],
        disambiguator: ListDisambiguator
    ) -> ListDescriptor? {
        if let exactDisambiguated = lists.first(where: {
            slugFor($0, includeSource: disambiguator.needsSourceDisambiguation(for: $0)) == slug
        }) {
            return exactDisambiguated
        }
        let matchingBase = lists.filter { $0.title.lowercased().replacingOccurrences(of: " ", with: "-") == slug }
        return matchingBase.first(where: \.isDefault) ?? matchingBase.first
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
