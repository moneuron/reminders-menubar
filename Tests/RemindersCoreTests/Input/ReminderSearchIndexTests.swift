import Foundation
import Testing
@testable import RemindersCore

@Suite("ReminderSearchIndex")
struct ReminderSearchIndexTests {
    private let parser = ReminderInputParser()

    private let lists: [ListDescriptor] = [
        ListDescriptor(id: "list-personal", title: "Personal"),
        ListDescriptor(id: "list-work", title: "Café Work"),
        ListDescriptor(id: "list-groceries", title: "Groceries"),
    ]

    private func makeIndex(_ reminders: [ReminderSnapshot]) -> ReminderSearchIndex {
        ReminderSearchIndex(reminders: reminders, lists: lists)
    }

    @Test("Search is case-, diacritic-, and width-insensitive across title, notes, list, tags, and URLs")
    func accentInsensitiveAcrossAllFields() {
        let reminders = [
            ReminderSnapshot(
                id: "r-title",
                calendarId: "list-personal",
                title: "Update Résumé for Über"
            ),
            ReminderSnapshot(
                id: "r-notes",
                calendarId: "list-personal",
                title: "Dentist",
                notes: "Bring naïve insurance form"
            ),
            ReminderSnapshot(
                id: "r-list",
                calendarId: "list-work",
                title: "Order espresso"
            ),
            ReminderSnapshot(
                id: "r-tag",
                calendarId: "list-personal",
                title: "Book train",
                tags: [ReminderTag("Montréal")]
            ),
            ReminderSnapshot(
                id: "r-url",
                calendarId: "list-personal",
                title: "Read docs",
                externalLinks: [ExternalLink(url: URL(string: "https://swift.org/testing-guide")!, source: .attached)]
            ),
        ]

        let index = makeIndex(reminders)
        let ctx = InputParserContext(lists: lists)

        func run(_ text: String) -> [SearchMatch] {
            let parsed = parser.parse(text, context: ctx)
            let query = ReminderSearchQuery.make(rawText: text, parsed: parsed, includeCompleted: true)
            return index.search(query)
        }

        let titleMatches = run("resume uber")
        #expect(titleMatches.map(\.id) == ["r-title"])
        #expect(titleMatches[0].matchedFields.contains(.title))

        let notesMatches = run("naive")
        #expect(notesMatches.map(\.id) == ["r-notes"])
        #expect(notesMatches[0].matchedFields.contains(.notes))

        let listMatches = run("cafe")
        #expect(listMatches.map(\.id) == ["r-list"])
        #expect(listMatches[0].matchedFields.contains(.list))

        let tagMatches = run("montreal")
        #expect(tagMatches.map(\.id) == ["r-tag"])
        #expect(tagMatches[0].matchedFields.contains(.tag))

        let urlMatches = run("testing-guide")
        #expect(urlMatches.map(\.id) == ["r-url"])
        #expect(urlMatches[0].matchedFields.contains(.url))
    }

    @Test("Indexes subtasks recursively and deduplicates by ID")
    func recursiveSubtasks() {
        let subtask = ReminderSnapshot(
            id: "sub-1",
            calendarId: "list-groceries",
            title: "Organic Oat Milk",
            parentId: "parent-1"
        )
        let parent = ReminderSnapshot(
            id: "parent-1",
            calendarId: "list-groceries",
            title: "Weekly Shop",
            subtasks: [subtask]
        )

        let index = makeIndex([parent, subtask]) // intentionally include duplicate to verify dedup
        let query = ReminderSearchQuery(rawText: "oat milk", rawTextTerms: ["oat", "milk"], cleanTextTerms: ["oat", "milk"])
        let matches = index.search(query)
        #expect(matches.map(\.id) == ["sub-1"])
    }

    @Test("Handles token-only queries, mixed date+text queries, and literal date-word searches")
    func unifiedSearchQueries() {
        let reminders = [
            ReminderSnapshot(id: "r-milk", calendarId: "list-groceries", title: "Buy milk", tags: [ReminderTag("errands")]),
            ReminderSnapshot(id: "r-bond", calendarId: "list-personal", title: "Watch Tomorrow Never Dies"),
            ReminderSnapshot(id: "r-work", calendarId: "list-work", title: "Prepare slides", tags: [ReminderTag("errands")]),
        ]

        let index = makeIndex(reminders)
        let ctx = InputParserContext(lists: lists, knownTags: [ReminderTag("errands")])

        // Token-only list filter
        let listOnlyParsed = parser.parse("@groceries", context: ctx)
        let listOnlyQuery = ReminderSearchQuery.make(rawText: "@groceries", parsed: listOnlyParsed, includeCompleted: true)
        #expect(index.search(listOnlyQuery).map(\.id) == ["r-milk"])

        // Token-only tag filter
        let tagOnlyParsed = parser.parse("#errands", context: ctx)
        let tagOnlyQuery = ReminderSearchQuery.make(rawText: "#errands", parsed: tagOnlyParsed, includeCompleted: true)
        #expect(Set(index.search(tagOnlyQuery).map(\.id)) == Set(["r-milk", "r-work"]))

        // Mixed natural-language add input still finds matching title via cleanTextTerms
        let mixedParsed = parser.parse("milk tomorrow @groceries", context: ctx)
        let mixedQuery = ReminderSearchQuery.make(rawText: "milk tomorrow @groceries", parsed: mixedParsed, includeCompleted: true)
        #expect(index.search(mixedQuery).map(\.id) == ["r-milk"])

        // Literal date word still finds reminders containing "Tomorrow" via rawTextTerms
        let literalDateParsed = parser.parse("tomorrow", context: ctx)
        let literalDateQuery = ReminderSearchQuery.make(rawText: "tomorrow", parsed: literalDateParsed, includeCompleted: true)
        #expect(index.search(literalDateQuery).map(\.id) == ["r-bond"])
    }

    @Test("Respects includeCompleted, allowedListIds, and deterministic ranking/tie-breakers")
    func filteringAndRanking() {
        let reminders = [
            ReminderSnapshot(id: "r-completed", calendarId: "list-personal", title: "Milk", isCompleted: true),
            ReminderSnapshot(id: "r-notes", calendarId: "list-personal", title: "Errand", notes: "Buy milk"),
            ReminderSnapshot(id: "r-prefix", calendarId: "list-personal", title: "Milk delivery"),
            ReminderSnapshot(id: "r-exact", calendarId: "list-personal", title: "Milk"),
            ReminderSnapshot(id: "r-other-list", calendarId: "list-groceries", title: "Milk"),
        ]

        let index = makeIndex(reminders)

        let queryAll = ReminderSearchQuery(
            rawText: "milk",
            rawTextTerms: ["milk"],
            cleanTextTerms: ["milk"],
            allowedListIds: nil,
            includeCompleted: true
        )
        let results = index.search(queryAll)
        // Exact incomplete matches first (sorted deterministically by id), then exact completed, then prefix, then notes
        #expect(results.first?.id == "r-exact")
        #expect(results[1].id == "r-other-list")
        #expect(results.last?.id == "r-notes")

        let queryScoped = ReminderSearchQuery(
            rawText: "milk",
            rawTextTerms: ["milk"],
            cleanTextTerms: ["milk"],
            allowedListIds: ["list-personal"],
            includeCompleted: false
        )
        #expect(index.search(queryScoped).map(\.id) == ["r-exact", "r-prefix", "r-notes"])
    }
}
