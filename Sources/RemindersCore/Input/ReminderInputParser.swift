import Foundation

/// Pure Swift 6 natural-language input parser and autocomplete engine.
/// Masks URLs and explicit tokens before English date parsing so tokens never collide with dates.
public struct ReminderInputParser: InputParserProtocol, Sendable {
    private let dateParser = EnglishDateParser()

    private static let allowedTagScalars: CharacterSet = {
        var set = CharacterSet.alphanumerics
        set.insert(charactersIn: "-_")
        return set
    }()

    private static let allowedListSlugScalars: CharacterSet = {
        var set = CharacterSet.alphanumerics
        set.insert(charactersIn: "-_")
        return set
    }()

    public init() {}

    // MARK: - Parsing

    public func parse(_ rawText: String, context: InputParserContext) -> ParsedReminderDraft {
        guard !rawText.isEmpty else {
            return .empty
        }

        var highlightSpans: [HighlightSpan] = []
        var excludedRanges: [Range<String.Index>] = []

        // 1. Shield URLs from both token and date parsing (URLs stay in title, not highlighted as draft tokens).
        let urlRanges = detectURLRanges(in: rawText)
        excludedRanges.append(contentsOf: urlRanges)

        // 2. Scan whitespace-delimited tokens for explicit metadata syntax.
        let listResolver = ListSlugResolver(lists: context.lists)
        let tokens = InputTextNormalizer.whitespaceTokens(in: rawText)

        var matchedListId: String?
        var matchedPriority: ReminderPriority = .none
        var isFlagged = false
        var isUrgent = false
        var matchedTags: [ReminderTag] = []
        var seenTagIds: Set<String> = []

        for (substring, range) in tokens {
            if urlRanges.contains(where: { $0.overlaps(range) }) {
                continue
            }

            let lower = substring.lowercased()

            // Flagged: !f (case-insensitive)
            if !isFlagged && lower == "!f" {
                isFlagged = true
                highlightSpans.append(HighlightSpan(range: range, kind: .flagged))
                excludedRanges.append(range)
                continue
            }

            // Urgent: !u (case-insensitive)
            if !isUrgent && lower == "!u" {
                isUrgent = true
                highlightSpans.append(HighlightSpan(range: range, kind: .urgent))
                excludedRanges.append(range)
                continue
            }

            // Priority: !, !!, !!!
            if matchedPriority == .none, let priority = parsePriorityToken(substring) {
                matchedPriority = priority
                highlightSpans.append(HighlightSpan(range: range, kind: .priority))
                excludedRanges.append(range)
                continue
            }

            // List: @list or /list (preserves trailing punctuation outside the matched span)
            if matchedListId == nil, let first = substring.first, first == "@" || first == "/" {
                let afterPrefix = rawText.index(after: range.lowerBound)
                let slugEnd = scanLeadingScalars(in: rawText, from: afterPrefix, upTo: range.upperBound, allowed: Self.allowedListSlugScalars)
                if slugEnd > afterPrefix {
                    let rawSlug = String(rawText[afterPrefix..<slugEnd])
                    if let resolvedList = listResolver.resolve(slug: rawSlug) {
                        let tokenRange = range.lowerBound..<slugEnd
                        matchedListId = resolvedList.id
                        highlightSpans.append(HighlightSpan(range: tokenRange, kind: .list(listId: resolvedList.id)))
                        excludedRanges.append(tokenRange)
                        continue
                    }
                }
            }

            // Tags: #tag (preserves trailing punctuation like "#work," outside the highlight/removal span)
            if substring.first == "#" {
                let afterHash = rawText.index(after: range.lowerBound)
                let tagEnd = scanLeadingScalars(in: rawText, from: afterHash, upTo: range.upperBound, allowed: Self.allowedTagScalars)
                if tagEnd > afterHash {
                    let rawTagName = String(rawText[afterHash..<tagEnd])
                    let canonicalName = resolveCanonicalTagName(rawTagName, knownTags: context.knownTags)
                    let tag = ReminderTag(canonicalName)
                    let tokenRange = range.lowerBound..<tagEnd
                    if seenTagIds.insert(tag.id).inserted {
                        matchedTags.append(tag)
                    }
                    highlightSpans.append(HighlightSpan(range: tokenRange, kind: .tag))
                    excludedRanges.append(tokenRange)
                    continue
                }
            }
        }

        // 3. Parse English recurrence phrases on unmasked spans (first match wins).
        var recurrence: ReminderRecurrence = .none
        if let recMatch = parseRecurrence(in: rawText, tokens: tokens, excluding: excludedRanges) {
            recurrence = recMatch.recurrence
            highlightSpans.append(HighlightSpan(range: recMatch.range, kind: .recurrence))
            excludedRanges.append(recMatch.range)
        }

        // 4. Parse English dates & times on unmasked spans.
        var dueDate: Date?
        var hasTime = false
        if let dateMatch = dateParser.parse(
            in: rawText,
            excluding: excludedRanges,
            now: context.now,
            calendar: context.calendar
        ) {
            dueDate = dateMatch.date
            hasTime = dateMatch.hasTime
            for dateRange in dateMatch.ranges {
                highlightSpans.append(HighlightSpan(range: dateRange, kind: .date))
            }
        }

        // 5. Sort spans (guaranteed non-overlapping) and compute clean title.
        highlightSpans.sort { $0.range.lowerBound < $1.range.lowerBound }
        let cleanTitle = removeHighlightSpans(highlightSpans, from: rawText)

        // 6. Apply pure domain invariants (urgent requires time; recurrence requires date; autoSuggestToday).
        var isAutoSuggestedDate = false
        if isUrgent {
            if let existingDate = dueDate {
                if !hasTime {
                    dueDate = Self.nextExactHour(of: existingDate, relativeTo: context.now, calendar: context.calendar)
                    hasTime = true
                }
            } else {
                dueDate = Self.nextExactHour(of: context.now, relativeTo: context.now, calendar: context.calendar)
                hasTime = true
            }
        } else if dueDate == nil {
            if recurrence != .none {
                dueDate = context.calendar.startOfDay(for: context.now)
                hasTime = false
            } else if context.autoSuggestToday && !cleanTitle.isEmpty {
                dueDate = context.calendar.startOfDay(for: context.now)
                hasTime = false
                isAutoSuggestedDate = true
            }
        }

        return ParsedReminderDraft(
            rawText: rawText,
            cleanTitle: cleanTitle,
            dueDate: dueDate,
            hasTime: hasTime,
            isAutoSuggestedDate: isAutoSuggestedDate,
            listId: matchedListId,
            priority: matchedPriority,
            isFlagged: isFlagged,
            isUrgent: isUrgent,
            tags: matchedTags,
            recurrence: recurrence,
            highlightSpans: highlightSpans
        )
    }

    // MARK: - Autocomplete

    public func autocompleteSuggestions(
        in rawText: String,
        cursor: String.Index,
        context: InputParserContext
    ) -> [AutocompleteSuggestion] {
        let clampedCursor = min(max(cursor, rawText.startIndex), rawText.endIndex)
        guard clampedCursor > rawText.startIndex else { return [] }

        // Walk backward from cursor to the start of the active token (stops at whitespace).
        var tokenStart = clampedCursor
        while tokenStart > rawText.startIndex {
            let prev = rawText.index(before: tokenStart)
            if rawText[prev].isWhitespace {
                break
            }
            tokenStart = prev
        }

        guard tokenStart < clampedCursor else { return [] }
        let triggerChar = rawText[tokenStart]
        guard triggerChar == "@" || triggerChar == "/" || triggerChar == "#" else {
            return []
        }

        // Token must begin at start of string or directly after whitespace.
        if tokenStart > rawText.startIndex {
            let beforeTrigger = rawText[rawText.index(before: tokenStart)]
            guard beforeTrigger.isWhitespace else { return [] }
        }

        let afterTrigger = rawText.index(after: tokenStart)
        let query = String(rawText[afterTrigger..<clampedCursor])
        let foldedQuery = InputTextNormalizer.fold(query)
        let replacementRange = tokenStart..<clampedCursor
        let maxSuggestions = 6

        if triggerChar == "#" {
            return tagSuggestions(
                foldedQuery: foldedQuery,
                knownTags: context.knownTags,
                replacementRange: replacementRange,
                limit: maxSuggestions
            )
        } else {
            return listSuggestions(
                triggerChar: triggerChar,
                foldedQuery: foldedQuery,
                lists: context.lists,
                replacementRange: replacementRange,
                limit: maxSuggestions
            )
        }
    }

    private func tagSuggestions(
        foldedQuery: String,
        knownTags: [ReminderTag],
        replacementRange: Range<String.Index>,
        limit: Int
    ) -> [AutocompleteSuggestion] {
        let matching = knownTags.filter { tag in
            let foldedName = InputTextNormalizer.fold(tag.name)
            if foldedQuery.isEmpty { return true }
            return foldedName.hasPrefix(foldedQuery) && foldedName != foldedQuery
        }

        let sorted = matching.sorted { lhs, rhs in
            if lhs.name.count != rhs.name.count {
                return lhs.name.count < rhs.name.count
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        return sorted.prefix(limit).map { tag in
            AutocompleteSuggestion(
                id: "tag:\(tag.id)",
                kind: .tag(tag),
                displayTitle: "#\(tag.name)",
                subtitle: nil,
                insertToken: "#\(tag.name)",
                replacementRange: replacementRange
            )
        }
    }

    private func listSuggestions(
        triggerChar: Character,
        foldedQuery: String,
        lists: [ListDescriptor],
        replacementRange: Range<String.Index>,
        limit: Int
    ) -> [AutocompleteSuggestion] {
        let resolver = ListSlugResolver(lists: lists)
        let entries = resolver.entries

        let matching = entries.filter { entry in
            if foldedQuery.isEmpty { return true }
            let foldedTitle = InputTextNormalizer.fold(entry.list.title)
            let matchesPrefix =
                entry.preferredSlug.hasPrefix(foldedQuery) ||
                entry.baseSlug.hasPrefix(foldedQuery) ||
                foldedTitle.hasPrefix(foldedQuery)
            // Keep showing disambiguated duplicates when user has only typed the shared base slug (e.g. "@work"),
            // but close autocomplete once the user has typed the exact disambiguated slug (e.g. "@work-icloud").
            let isAlreadyComplete = entry.preferredSlug == foldedQuery && (!entry.hasBaseCollision || entry.preferredSlug != entry.baseSlug)
            return matchesPrefix && !isAlreadyComplete
        }

        let sorted = matching.sorted { lhs, rhs in
            if lhs.list.isDefault != rhs.list.isDefault {
                return lhs.list.isDefault
            }
            if lhs.preferredSlug.count != rhs.preferredSlug.count {
                return lhs.preferredSlug.count < rhs.preferredSlug.count
            }
            return lhs.list.title.localizedCaseInsensitiveCompare(rhs.list.title) == .orderedAscending
        }

        return sorted.prefix(limit).map { entry in
            AutocompleteSuggestion(
                id: "list:\(entry.list.id)",
                kind: .list(listId: entry.list.id),
                displayTitle: entry.list.title,
                subtitle: entry.hasBaseCollision ? entry.list.sourceTitle : nil,
                insertToken: "\(triggerChar)\(entry.preferredSlug)",
                replacementRange: replacementRange
            )
        }
    }

    // MARK: - Helpers

    private func parsePriorityToken(_ token: Substring) -> ReminderPriority? {
        switch token {
        case "!": .low
        case "!!": .medium
        case "!!!": .high
        default: nil
        }
    }

    private func resolveCanonicalTagName(_ rawTag: String, knownTags: [ReminderTag]) -> String {
        let exactTarget = ReminderTag(rawTag)
        if let exact = knownTags.first(where: { $0 == exactTarget }) {
            return exact.name
        }
        let folded = InputTextNormalizer.fold(rawTag)
        if let foldedMatch = knownTags.first(where: { InputTextNormalizer.fold($0.name) == folded }) {
            return foldedMatch.name
        }
        return rawTag
    }

    private func parseRecurrence(
        in text: String,
        tokens: [(substring: Substring, range: Range<String.Index>)],
        excluding excludedRanges: [Range<String.Index>]
    ) -> (recurrence: ReminderRecurrence, range: Range<String.Index>)? {
        let isExcluded = tokens.map { _, range in
            excludedRanges.contains { $0.overlaps(range) }
        }

        for i in tokens.indices {
            if isExcluded[i] { continue }
            let word = trimPunctuation(tokens[i].substring).lowercased()

            // Two-word phrases: "every day", "every week", "every month", "every year"
            if word == "every", i + 1 < tokens.count, !isExcluded[i + 1] {
                let nextWord = trimPunctuation(tokens[i + 1].substring).lowercased()
                let matched: ReminderRecurrence? = switch nextWord {
                case "day": .daily
                case "week": .weekly
                case "month": .monthly
                case "year": .yearly
                default: nil
                }
                if let matched {
                    let end = trimmedRange(in: text, range: tokens[i + 1].range).upperBound
                    return (matched, tokens[i].range.lowerBound..<end)
                }
            }

            // Single-word phrases: "daily", "weekly", "monthly", "yearly"
            let single: ReminderRecurrence? = switch word {
            case "daily": .daily
            case "weekly": .weekly
            case "monthly": .monthly
            case "yearly": .yearly
            default: nil
            }
            if let single {
                return (single, trimmedRange(in: text, range: tokens[i].range))
            }
        }

        return nil
    }

    private func detectURLRanges(in text: String) -> [Range<String.Index>] {
        let tokens = InputTextNormalizer.whitespaceTokens(in: text)
        var ranges: [Range<String.Index>] = []
        for (sub, range) in tokens {
            let lower = sub.lowercased()
            if lower.hasPrefix("https://") || lower.hasPrefix("http://") || lower.hasPrefix("mailto:") || lower.hasPrefix("www.") {
                ranges.append(range)
            }
        }
        return ranges
    }

    private func scanLeadingScalars(
        in text: String,
        from start: String.Index,
        upTo limit: String.Index,
        allowed: CharacterSet
    ) -> String.Index {
        var idx = start
        while idx < limit {
            let ch = text[idx]
            let precomposed = String(ch).precomposedStringWithCanonicalMapping
            if precomposed.unicodeScalars.allSatisfy({ allowed.contains($0) }) {
                idx = text.index(after: idx)
            } else {
                break
            }
        }
        return idx
    }

    private func trimPunctuation(_ sub: Substring) -> Substring {
        let punct = CharacterSet(charactersIn: ",.;!?()[]{}\"'")
        var result = sub
        while let first = result.first, first.unicodeScalars.allSatisfy({ punct.contains($0) }) {
            result = result.dropFirst()
        }
        while let last = result.last, last.unicodeScalars.allSatisfy({ punct.contains($0) }) {
            result = result.dropLast()
        }
        return result
    }

    private func trimmedRange(in text: String, range: Range<String.Index>) -> Range<String.Index> {
        let punct = CharacterSet(charactersIn: ",.;!?()[]{}\"'")
        var start = range.lowerBound
        var end = range.upperBound
        while start < end && text[start].unicodeScalars.allSatisfy({ punct.contains($0) }) {
            start = text.index(after: start)
        }
        while end > start {
            let prev = text.index(before: end)
            if text[prev].unicodeScalars.allSatisfy({ punct.contains($0) }) {
                end = prev
            } else {
                break
            }
        }
        return start..<end
    }

    private func removeHighlightSpans(_ spans: [HighlightSpan], from text: String) -> String {
        guard !spans.isEmpty else {
            return collapseWhitespace(text)
        }

        // Merge any overlapping ranges defensively (spans are already non-overlapping and sorted).
        var merged: [Range<String.Index>] = []
        for span in spans {
            if let last = merged.last, span.range.lowerBound <= last.upperBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, span.range.upperBound)
            } else {
                merged.append(span.range)
            }
        }

        var result = ""
        var cursor = text.startIndex
        for range in merged {
            if cursor < range.lowerBound {
                result.append(contentsOf: text[cursor..<range.lowerBound])
            }
            cursor = range.upperBound
        }
        if cursor < text.endIndex {
            result.append(contentsOf: text[cursor..<text.endIndex])
        }

        return collapseWhitespace(result)
    }

    private func collapseWhitespace(_ text: String) -> String {
        var result = ""
        var inWhitespace = false

        for ch in text {
            if ch.isWhitespace {
                if !result.isEmpty && !inWhitespace {
                    result.append(" ")
                    inWhitespace = true
                }
            } else {
                // Avoid stray space right before punctuation left behind after stripping a token (e.g. "Call #work, Bob" -> "Call, Bob").
                if inWhitespace && (ch == "," || ch == "." || ch == ";" || ch == ":" || ch == "?" || ch == "!") {
                    if result.last == " " {
                        result.removeLast()
                    }
                }
                result.append(ch)
                inWhitespace = false
            }
        }

        if result.last == " " {
            result.removeLast()
        }
        return result
    }

    static func nextExactHour(of targetDate: Date, relativeTo now: Date, calendar: Calendar) -> Date {
        let nowHour = calendar.component(.hour, from: now)
        let targetHour: Int
        if let nextHourDate = calendar.date(byAdding: .hour, value: 1, to: now),
           calendar.isDate(nextHourDate, inSameDayAs: now) {
            targetHour = nowHour + 1
        } else {
            targetHour = nowHour
        }
        return calendar.date(bySettingHour: targetHour, minute: 0, second: 0, of: targetDate) ?? targetDate
    }
}

// MARK: - List Slug Disambiguation

/// Resolves `@list` / `/list` tokens without silently dropping same-name lists.
struct ListSlugResolver: Sendable {
    struct Entry: Sendable {
        let list: ListDescriptor
        let baseSlug: String
        let preferredSlug: String
        let hasBaseCollision: Bool
    }

    let entries: [Entry]
    private let byExactSlug: [String: ListDescriptor]
    private let byBaseSlug: [String: ListDescriptor]

    init(lists: [ListDescriptor]) {
        // Prefer writable lists for creation/autocomplete; fall back to all lists if none are writable.
        let writable = lists.filter(\.allowsContentModifications)
        let candidates = writable.isEmpty ? lists : writable

        // Count base slug collisions
        var baseCounts: [String: Int] = [:]
        let baseSlugs = candidates.map { InputTextNormalizer.slug($0.title) }
        for slug in baseSlugs where !slug.isEmpty {
            baseCounts[slug, default: 0] += 1
        }

        var usedPreferredSlugs: Set<String> = []
        var builtEntries: [Entry] = []
        var exactLookup: [String: ListDescriptor] = [:]
        var baseLookup: [String: ListDescriptor] = [:]

        // First pick deterministic default winner for each base slug (isDefault wins, else first in order).
        for (list, baseSlug) in zip(candidates, baseSlugs) where !baseSlug.isEmpty {
            if let existing = baseLookup[baseSlug] {
                if !existing.isDefault && list.isDefault {
                    baseLookup[baseSlug] = list
                }
            } else {
                baseLookup[baseSlug] = list
            }
        }

        for (list, baseSlug) in zip(candidates, baseSlugs) where !baseSlug.isEmpty {
            let hasCollision = (baseCounts[baseSlug] ?? 0) > 1
            var preferredSlug = baseSlug

            if hasCollision {
                if let sourceTitle = list.sourceTitle, !sourceTitle.isEmpty {
                    let sourceSlug = InputTextNormalizer.slug(sourceTitle)
                    if !sourceSlug.isEmpty {
                        preferredSlug = "\(baseSlug)-\(sourceSlug)"
                    }
                }
                if usedPreferredSlugs.contains(preferredSlug) || preferredSlug == baseSlug {
                    var suffix = 2
                    var candidate = "\(preferredSlug)-\(suffix)"
                    while usedPreferredSlugs.contains(candidate) {
                        suffix += 1
                        candidate = "\(preferredSlug)-\(suffix)"
                    }
                    if usedPreferredSlugs.contains(preferredSlug) {
                        preferredSlug = candidate
                    }
                }
            }

            usedPreferredSlugs.insert(preferredSlug)
            exactLookup[preferredSlug] = list

            builtEntries.append(Entry(
                list: list,
                baseSlug: baseSlug,
                preferredSlug: preferredSlug,
                hasBaseCollision: hasCollision
            ))
        }

        self.entries = builtEntries
        self.byExactSlug = exactLookup
        self.byBaseSlug = baseLookup
    }

    func resolve(slug rawSlug: String) -> ListDescriptor? {
        let normalized = InputTextNormalizer.slug(rawSlug)
        guard !normalized.isEmpty else { return nil }
        if let exact = byExactSlug[normalized] {
            return exact
        }
        return byBaseSlug[normalized]
    }
}
