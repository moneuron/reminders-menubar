import Foundation

public enum SearchMatchedField: Sendable, Equatable, Hashable {
    case title
    case notes
    case list
    case tag
    case url
}

public struct ReminderSearchQuery: Sendable, Equatable {
    public let rawText: String
    public let rawTextTerms: [String]
    public let cleanTextTerms: [String]
    public let requiredListId: String?
    public let requiredTags: [ReminderTag]
    public let allowedListIds: Set<String>?
    public let includeCompleted: Bool

    public init(
        rawText: String,
        rawTextTerms: [String],
        cleanTextTerms: [String],
        requiredListId: String? = nil,
        requiredTags: [ReminderTag] = [],
        allowedListIds: Set<String>? = nil,
        includeCompleted: Bool = true
    ) {
        self.rawText = rawText
        self.rawTextTerms = rawTextTerms
        self.cleanTextTerms = cleanTextTerms
        self.requiredListId = requiredListId
        self.requiredTags = requiredTags
        self.allowedListIds = allowedListIds
        self.includeCompleted = includeCompleted
    }

    public var isEmpty: Bool {
        rawTextTerms.isEmpty &&
        cleanTextTerms.isEmpty &&
        requiredListId == nil &&
        requiredTags.isEmpty
    }

    public static func make(
        rawText: String,
        parsed: ParsedReminderDraft,
        includeCompleted: Bool,
        allowedListIds: Set<String>? = nil
    ) -> ReminderSearchQuery {
        // Ranges of explicit non-date syntax tokens (matched list, tags, priority, flag, urgent, recurrence)
        let syntaxRanges: [Range<String.Index>] = parsed.highlightSpans.compactMap { span in
            switch span.kind {
            case .date:
                return nil
            case .list, .tag, .priority, .flagged, .urgent, .recurrence:
                return span.range
            }
        }

        let rawTextTerms = InputTextNormalizer.whitespaceTokens(in: rawText)
            .compactMap { sub, range -> String? in
                if syntaxRanges.contains(where: { $0.overlaps(range) }) {
                    return nil
                }
                let folded = InputTextNormalizer.fold(String(sub))
                return folded.isEmpty ? nil : folded
            }

        let cleanTextTerms = InputTextNormalizer.whitespaceTokens(in: parsed.cleanTitle)
            .compactMap { sub, _ -> String? in
                let folded = InputTextNormalizer.fold(String(sub))
                return folded.isEmpty ? nil : folded
            }

        return ReminderSearchQuery(
            rawText: rawText,
            rawTextTerms: rawTextTerms,
            cleanTextTerms: cleanTextTerms,
            requiredListId: parsed.listId,
            requiredTags: parsed.tags,
            allowedListIds: allowedListIds,
            includeCompleted: includeCompleted
        )
    }
}

public struct SearchMatch: Sendable, Equatable, Identifiable {
    public let reminder: ReminderSnapshot
    public let score: Int
    public let matchedFields: Set<SearchMatchedField>

    public var id: String { reminder.id }

    public init(
        reminder: ReminderSnapshot,
        score: Int,
        matchedFields: Set<SearchMatchedField>
    ) {
        self.reminder = reminder
        self.score = score
        self.matchedFields = matchedFields
    }
}

public protocol ReminderSearchIndexProtocol: Sendable {
    func search(_ query: ReminderSearchQuery) -> [SearchMatch]
}

/// Immutable, pre-folded search index supporting accent-, case-, and width-insensitive matching
/// across title, notes, list title, tags, URLs, and recursively indexed subtasks.
public struct ReminderSearchIndex: ReminderSearchIndexProtocol, Sendable {
    private struct Entry: Sendable {
        let reminder: ReminderSnapshot
        let foldedTitle: String
        let foldedNotes: String
        let foldedListTitle: String
        let foldedTagNames: [String]
        let foldedURLs: [String]
    }

    private let entries: [Entry]

    public static let empty = ReminderSearchIndex(reminders: [], lists: [])

    public init(reminders: [ReminderSnapshot], lists: [ListDescriptor]) {
        let listTitleById = Dictionary(uniqueKeysWithValues: lists.map {
            ($0.id, InputTextNormalizer.fold($0.title))
        })

        var built: [Entry] = []
        var seenIds: Set<String> = []

        func indexRecursively(_ snapshot: ReminderSnapshot) {
            if seenIds.insert(snapshot.id).inserted {
                let entry = Entry(
                    reminder: snapshot,
                    foldedTitle: InputTextNormalizer.fold(snapshot.title),
                    foldedNotes: InputTextNormalizer.fold(snapshot.notes ?? ""),
                    foldedListTitle: listTitleById[snapshot.calendarId] ?? "",
                    foldedTagNames: snapshot.tags.map { InputTextNormalizer.fold($0.name) },
                    foldedURLs: snapshot.externalLinks.map { InputTextNormalizer.fold($0.url.absoluteString) }
                )
                built.append(entry)
            }
            for subtask in snapshot.subtasks {
                indexRecursively(subtask)
            }
        }

        for reminder in reminders {
            indexRecursively(reminder)
        }

        self.entries = built
    }

    public func search(_ query: ReminderSearchQuery) -> [SearchMatch] {
        guard !query.isEmpty else { return [] }

        let requiredTagFoldedNames = query.requiredTags.map { InputTextNormalizer.fold($0.name) }
        let joinedRawQuery = query.rawTextTerms.joined(separator: " ")

        var matches: [SearchMatch] = []
        matches.reserveCapacity(min(entries.count, 32))

        for entry in entries {
            let reminder = entry.reminder

            if !query.includeCompleted && reminder.isCompleted {
                continue
            }

            if let allowedListIds = query.allowedListIds, !allowedListIds.contains(reminder.calendarId) {
                continue
            }

            if let requiredListId = query.requiredListId, reminder.calendarId != requiredListId {
                continue
            }

            if !requiredTagFoldedNames.isEmpty {
                let hasAllTags = requiredTagFoldedNames.allSatisfy { required in
                    entry.foldedTagNames.contains(required)
                }
                if !hasAllTags { continue }
            }

            var matchedFields: Set<SearchMatchedField> = []
            if query.requiredListId != nil {
                matchedFields.insert(.list)
            }
            if !requiredTagFoldedNames.isEmpty {
                matchedFields.insert(.tag)
            }

            let evaluation: (score: Int, fields: Set<SearchMatchedField>)?
            if !query.rawTextTerms.isEmpty {
                if let rawEval = evaluate(terms: query.rawTextTerms, joinedTerms: joinedRawQuery, against: entry) {
                    // Bonus for matching full raw query over date-stripped fallback
                    evaluation = (rawEval.score + 3, rawEval.fields)
                } else if !query.cleanTextTerms.isEmpty && query.cleanTextTerms != query.rawTextTerms {
                    let joinedClean = query.cleanTextTerms.joined(separator: " ")
                    evaluation = evaluate(terms: query.cleanTextTerms, joinedTerms: joinedClean, against: entry)
                } else {
                    evaluation = nil
                }
            } else if !query.cleanTextTerms.isEmpty {
                let joinedClean = query.cleanTextTerms.joined(separator: " ")
                evaluation = evaluate(terms: query.cleanTextTerms, joinedTerms: joinedClean, against: entry)
            } else {
                // Token-only filter query (e.g. "@work" or "#errands")
                evaluation = (score: 10, fields: [])
            }

            guard let eval = evaluation else { continue }
            matchedFields.formUnion(eval.fields)

            var totalScore = eval.score
            if !reminder.isCompleted {
                totalScore += 5
            }

            matches.append(SearchMatch(
                reminder: reminder,
                score: totalScore,
                matchedFields: matchedFields
            ))
        }

        return matches.sorted(by: Self.areOrderedBefore)
    }

    private func evaluate(
        terms: [String],
        joinedTerms: String,
        against entry: Entry
    ) -> (score: Int, fields: Set<SearchMatchedField>)? {
        var score = 0
        var fields: Set<SearchMatchedField> = []

        for term in terms {
            var termMatched = false

            if entry.foldedTitle.contains(term) {
                termMatched = true
                fields.insert(.title)
                score += 6
                if entry.foldedTitle.hasPrefix(term) {
                    score += 2
                }
            }

            let tagQuery = term.hasPrefix("#") ? String(term.dropFirst()) : term
            if !tagQuery.isEmpty && entry.foldedTagNames.contains(where: { $0.contains(tagQuery) }) {
                termMatched = true
                fields.insert(.tag)
                score += 4
            }

            let listQuery = (term.hasPrefix("@") || term.hasPrefix("/")) ? String(term.dropFirst()) : term
            if !listQuery.isEmpty && entry.foldedListTitle.contains(listQuery) {
                termMatched = true
                fields.insert(.list)
                score += 3
            }

            if !entry.foldedNotes.isEmpty && entry.foldedNotes.contains(term) {
                termMatched = true
                fields.insert(.notes)
                score += 2
            }

            if entry.foldedURLs.contains(where: { $0.contains(term) }) {
                termMatched = true
                fields.insert(.url)
                score += 1
            }

            guard termMatched else { return nil }
        }

        if !joinedTerms.isEmpty {
            if entry.foldedTitle == joinedTerms {
                score += 20
            } else if entry.foldedTitle.hasPrefix(joinedTerms) {
                score += 10
            }
        }

        return (score, fields)
    }

    private static func areOrderedBefore(_ lhs: SearchMatch, _ rhs: SearchMatch) -> Bool {
        if lhs.score != rhs.score {
            return lhs.score > rhs.score
        }
        if lhs.reminder.isCompleted != rhs.reminder.isCompleted {
            return !lhs.reminder.isCompleted
        }
        switch (lhs.reminder.dueDate, rhs.reminder.dueDate) {
        case let (lDate?, rDate?) where lDate != rDate:
            return lDate < rDate
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        default:
            break
        }
        let titleCmp = lhs.reminder.title.localizedCaseInsensitiveCompare(rhs.reminder.title)
        if titleCmp != .orderedSame {
            return titleCmp == .orderedAscending
        }
        return lhs.reminder.id < rhs.reminder.id
    }
}
