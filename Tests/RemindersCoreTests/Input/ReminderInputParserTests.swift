import Foundation
import Testing
@testable import RemindersCore

@Suite("ReminderInputParser & EnglishDateParser")
struct ReminderInputParserTests {
    private let parser = ReminderInputParser()

    /// Fixed UTC calendar & reference date: Wednesday, 2026-03-11 10:15:00 UTC.
    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private var fixedNow: Date {
        utcCalendar.date(from: DateComponents(year: 2026, month: 3, day: 11, hour: 10, minute: 15, second: 0))!
    }

    private func makeDate(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        hour: Int = 0,
        minute: Int = 0
    ) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: 0))!
    }

    private func makeContext(
        lists: [ListDescriptor] = [],
        knownTags: [ReminderTag] = [],
        defaultListId: String? = nil,
        autoSuggestToday: Bool = false
    ) -> InputParserContext {
        InputParserContext(
            now: fixedNow,
            calendar: utcCalendar,
            lists: lists,
            knownTags: knownTags,
            defaultListId: defaultListId,
            autoSuggestToday: autoSuggestToday
        )
    }

    // MARK: - Relative Dates & Times

    @Test("Parses today, tomorrow, tonight, and parts of day")
    func relativeDays() {
        let ctx = makeContext()

        let today = parser.parse("Pay bills today", context: ctx)
        #expect(today.cleanTitle == "Pay bills")
        #expect(today.dueDate == makeDate(2026, 3, 11))
        #expect(today.hasTime == false)

        let tomorrow = parser.parse("Ship package tomorrow", context: ctx)
        #expect(tomorrow.cleanTitle == "Ship package")
        #expect(tomorrow.dueDate == makeDate(2026, 3, 12))
        #expect(tomorrow.hasTime == false)

        let tonight = parser.parse("Read book tonight", context: ctx)
        #expect(tonight.cleanTitle == "Read book")
        #expect(tonight.dueDate == makeDate(2026, 3, 11, hour: 20, minute: 0))
        #expect(tonight.hasTime == true)

        let tomorrowMorning = parser.parse("Standup tomorrow morning", context: ctx)
        #expect(tomorrowMorning.cleanTitle == "Standup")
        #expect(tomorrowMorning.dueDate == makeDate(2026, 3, 12, hour: 9, minute: 0))
        #expect(tomorrowMorning.hasTime == true)
    }

    @Test("Parses relative durations like 'in 2 hours' and 'in 3 days'")
    func relativeDurations() {
        let ctx = makeContext()

        let inHours = parser.parse("Check oven in 2 hours", context: ctx)
        #expect(inHours.cleanTitle == "Check oven")
        #expect(inHours.dueDate == makeDate(2026, 3, 11, hour: 12, minute: 15))
        #expect(inHours.hasTime == true)

        let inDays = parser.parse("Follow up in 3 days", context: ctx)
        #expect(inDays.cleanTitle == "Follow up")
        #expect(inDays.dueDate == makeDate(2026, 3, 14))
        #expect(inDays.hasTime == false)

        let inAnHour = parser.parse("Stretch in an hour", context: ctx)
        #expect(inAnHour.cleanTitle == "Stretch")
        #expect(inAnHour.dueDate == makeDate(2026, 3, 11, hour: 11, minute: 15))
        #expect(inAnHour.hasTime == true)
    }

    @Test("Parses weekdays including bare, 'this', 'next', and same-day rollover")
    func weekdays() {
        let ctx = makeContext() // Wednesday Mar 11, 2026

        let fri = parser.parse("Demo on Friday", context: ctx)
        #expect(fri.cleanTitle == "Demo")
        #expect(fri.dueDate == makeDate(2026, 3, 13))

        let wed = parser.parse("Retro wednesday", context: ctx)
        #expect(wed.cleanTitle == "Retro")
        #expect(wed.dueDate == makeDate(2026, 3, 18)) // strictly upcoming (+7d)

        let thisWed = parser.parse("Retro this wednesday", context: ctx)
        #expect(thisWed.dueDate == makeDate(2026, 3, 11))

        let nextFri = parser.parse("Sync next friday", context: ctx)
        #expect(nextFri.cleanTitle == "Sync")
        #expect(nextFri.dueDate == makeDate(2026, 3, 20))
    }

    @Test("Parses explicit month/day, rolls past month/day to next year, and ignores cooking fractions")
    func explicitAndNumericDates() {
        let ctx = makeContext() // Mar 11, 2026

        let pastMonthDay = parser.parse("Renew passport on Feb 2nd", context: ctx)
        #expect(pastMonthDay.cleanTitle == "Renew passport")
        #expect(pastMonthDay.dueDate == makeDate(2027, 2, 2))

        let dayOfMonth = parser.parse("Tax filing 15th of April", context: ctx)
        #expect(dayOfMonth.cleanTitle == "Tax filing")
        #expect(dayOfMonth.dueDate == makeDate(2026, 4, 15))

        let iso = parser.parse("Launch 2026-06-01", context: ctx)
        #expect(iso.cleanTitle == "Launch")
        #expect(iso.dueDate == makeDate(2026, 6, 1))

        let fraction = parser.parse("Buy 1/2 gallon milk tomorrow", context: ctx)
        #expect(fraction.cleanTitle == "Buy 1/2 gallon milk")
        #expect(fraction.dueDate == makeDate(2026, 3, 12))
    }

    @Test("Parses standalone times, past-time rollover, and combined date+time in either order")
    func timesAndCombinedDateTime() {
        let ctx = makeContext() // Mar 11, 2026 10:15 UTC

        let futureTime = parser.parse("Call mom at 5pm", context: ctx)
        #expect(futureTime.cleanTitle == "Call mom")
        #expect(futureTime.dueDate == makeDate(2026, 3, 11, hour: 17, minute: 0))
        #expect(futureTime.hasTime == true)

        let pastTime = parser.parse("Standup at 9:30 am", context: ctx)
        #expect(pastTime.cleanTitle == "Standup")
        #expect(pastTime.dueDate == makeDate(2026, 3, 12, hour: 9, minute: 30))
        #expect(pastTime.hasTime == true)

        let dateThenTime = parser.parse("Dentist tomorrow at 14:30", context: ctx)
        #expect(dateThenTime.cleanTitle == "Dentist")
        #expect(dateThenTime.dueDate == makeDate(2026, 3, 12, hour: 14, minute: 30))
        #expect(dateThenTime.hasTime == true)
        #expect(dateThenTime.highlightSpans.count == 1) // adjacent date + time merged into one span

        let timeThenDate = parser.parse("5pm tomorrow pick up keys", context: ctx)
        #expect(timeThenDate.cleanTitle == "pick up keys")
        #expect(timeThenDate.dueDate == makeDate(2026, 3, 12, hour: 17, minute: 0))
        #expect(timeThenDate.highlightSpans.count == 1)

        let splitDateTime = parser.parse("5pm call mom tomorrow", context: ctx)
        #expect(splitDateTime.cleanTitle == "call mom")
        #expect(splitDateTime.dueDate == makeDate(2026, 3, 12, hour: 17, minute: 0))
        #expect(splitDateTime.highlightSpans.count == 2) // two separate non-overlapping .date spans
    }

    // MARK: - Tokens, Recurrence, Invariants & Collision Prevention

    @Test("Parses priority, case-insensitive flag/urgent, tags with preserved punctuation, and recurrence")
    func tokensAndPunctuation() {
        let knownTags = [ReminderTag("Work"), ReminderTag("Errands")]
        let ctx = makeContext(knownTags: knownTags)

        let parsed = parser.parse("Email #work, team !! !F every week", context: ctx)
        #expect(parsed.cleanTitle == "Email, team")
        #expect(parsed.tags == [ReminderTag("Work")])
        #expect(parsed.priority == .medium)
        #expect(parsed.isFlagged == true)
        #expect(parsed.isUrgent == false)
        #expect(parsed.recurrence == .weekly)
        // Recurrence without explicit date defaults to today
        #expect(parsed.dueDate == makeDate(2026, 3, 11))
        #expect(parsed.hasTime == false)
    }

    @Test("Urgent (!u) forces next exact hour purely and removing !u cleanly reverts")
    func urgentPurity() {
        let ctx = makeContext() // 10:15 UTC -> next exact hour is 11:00

        let withUrgent = parser.parse("Submit form tomorrow !U", context: ctx)
        #expect(withUrgent.isUrgent == true)
        #expect(withUrgent.hasTime == true)
        #expect(withUrgent.dueDate == makeDate(2026, 3, 12, hour: 11, minute: 0))

        let withoutUrgent = parser.parse("Submit form tomorrow", context: ctx)
        #expect(withoutUrgent.isUrgent == false)
        #expect(withoutUrgent.hasTime == false)
        #expect(withoutUrgent.dueDate == makeDate(2026, 3, 12, hour: 0, minute: 0))
    }

    @Test("Tokens and URLs never collide with date parsing; highlight spans are sorted and non-overlapping")
    func collisionPrevention() {
        let lists = [
            ListDescriptor(id: "list-today", title: "Today"),
            ListDescriptor(id: "list-may", title: "May"),
        ]
        let ctx = makeContext(lists: lists)

        let urlInput = parser.parse("Read https://example.com/2026-05-14#friday #friday /today", context: ctx)
        #expect(urlInput.cleanTitle == "Read https://example.com/2026-05-14#friday")
        #expect(urlInput.dueDate == nil)
        #expect(urlInput.tags == [ReminderTag("friday")])
        #expect(urlInput.listId == "list-today")

        // Verify spans are strictly sorted and non-overlapping
        for pair in zip(urlInput.highlightSpans, urlInput.highlightSpans.dropFirst()) {
            #expect(pair.0.range.upperBound <= pair.1.range.lowerBound)
        }
    }

    @Test("Deterministic tag order, deduplication, and Unicode whitespace handling")
    func tagOrderingAndWhitespace() {
        let ctx = makeContext(knownTags: [ReminderTag("Alpha"), ReminderTag("Beta")])
        let parsed = parser.parse("Fix\tbug\u{00A0}#beta   #alpha  #BETA   tomorrow", context: ctx)

        #expect(parsed.cleanTitle == "Fix bug")
        #expect(parsed.tags.map(\.name) == ["Beta", "Alpha"])
        #expect(parsed.dueDate == makeDate(2026, 3, 12))
    }

    @Test("autoSuggestToday applies only when no date parsed and title is non-empty")
    func autoSuggestToday() {
        let ctx = makeContext(autoSuggestToday: true)

        let plain = parser.parse("Water plants", context: ctx)
        #expect(plain.dueDate == makeDate(2026, 3, 11))
        #expect(plain.isAutoSuggestedDate == true)

        let tokenOnly = parser.parse("#home", context: ctx)
        #expect(tokenOnly.canCreate == false)
        #expect(tokenOnly.dueDate == nil)
        #expect(tokenOnly.isAutoSuggestedDate == false)
    }

    // MARK: - Same-Name Lists & Autocomplete

    @Test("Disambiguates same-name lists by sourceTitle and prefers default/writable lists")
    func sameNameLists() {
        let lists = [
            ListDescriptor(id: "work-ro", title: "Work", sourceTitle: "Subscribed", isDefault: false, allowsContentModifications: false),
            ListDescriptor(id: "work-ex", title: "Work", sourceTitle: "Exchange", isDefault: false, allowsContentModifications: true),
            ListDescriptor(id: "work-ic", title: "Work", sourceTitle: "iCloud", isDefault: true, allowsContentModifications: true),
            ListDescriptor(id: "cafe", title: "Café", sourceTitle: "iCloud", isDefault: false, allowsContentModifications: true),
        ]
        let ctx = makeContext(lists: lists)

        let explicitExchange = parser.parse("Send invoice @work-exchange", context: ctx)
        #expect(explicitExchange.listId == "work-ex")
        #expect(explicitExchange.cleanTitle == "Send invoice")

        let explicitICloud = parser.parse("Plan Q2 /work-icloud", context: ctx)
        #expect(explicitICloud.listId == "work-ic")
        #expect(explicitICloud.cleanTitle == "Plan Q2")

        // Unqualified @work picks the default writable list rather than overwriting silently
        let unqualified = parser.parse("Check email @work", context: ctx)
        #expect(unqualified.listId == "work-ic")

        // Accent-insensitive list matching
        let accented = parser.parse("Buy beans @cafe", context: ctx)
        #expect(accented.listId == "cafe")
    }

    @Test("Autocomplete surfaces disambiguated same-name lists and handles emoji safely")
    func autocompleteListsAndTags() {
        let lists = [
            ListDescriptor(id: "work-ex", title: "Work", sourceTitle: "Exchange", isDefault: false),
            ListDescriptor(id: "work-ic", title: "Work", sourceTitle: "iCloud", isDefault: true),
            ListDescriptor(id: "ro", title: "Work", sourceTitle: "ReadOnly", isDefault: false, allowsContentModifications: false),
        ]
        let tags = [ReminderTag("Errands"), ReminderTag("Email"), ReminderTag("Café")]
        let ctx = makeContext(lists: lists, knownTags: tags)

        let listInput = "Buy coffee @wo"
        let listSuggestions = parser.autocompleteSuggestions(in: listInput, cursor: listInput.endIndex, context: ctx)
        #expect(listSuggestions.count == 2) // read-only excluded, both writable Work lists shown
        #expect(listSuggestions[0].insertToken == "@work-icloud")
        #expect(listSuggestions[0].subtitle == "iCloud")
        #expect(listSuggestions[1].insertToken == "@work-exchange")
        #expect(listSuggestions[1].subtitle == "Exchange")

        // Typing the shared base slug "@work" keeps both disambiguated options visible,
        // while typing the full disambiguated slug "@work-icloud" closes autocomplete.
        let baseInput = "Buy coffee @work"
        #expect(parser.autocompleteSuggestions(in: baseInput, cursor: baseInput.endIndex, context: ctx).count == 2)
        let exactInput = "Buy coffee @work-icloud"
        #expect(parser.autocompleteSuggestions(in: exactInput, cursor: exactInput.endIndex, context: ctx).isEmpty)

        // Emoji right before space + #tag must not crash or miscompute replacementRange
        let emojiInput = "☕️ #ca"
        let tagSuggestions = parser.autocompleteSuggestions(in: emojiInput, cursor: emojiInput.endIndex, context: ctx)
        #expect(tagSuggestions.count == 1)
        #expect(tagSuggestions[0].insertToken == "#Café")
        #expect(String(emojiInput[tagSuggestions[0].replacementRange]) == "#ca")
    }
}
