import Foundation
import RemindersCore
import Testing

@Suite("ReminderCopyFormatter")
struct ReminderCopyFormatterTests {
    @Test("Formats reminder with title, notes, date, and attached URL cleanly")
    func formatsCleanFixedCopy() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let due = cal.date(from: DateComponents(year: 2026, month: 6, day: 15))!

        let full = ReminderSnapshot(
            id: "r1",
            calendarId: "l1",
            title: "Ship v1.0",
            notes: "Verify entitlements",
            dueDate: due,
            hasTime: false,
            priority: .high,
            externalLinks: [ExternalLink(url: URL(string: "https://example.com")!, source: .attached)]
        )

        let formatted = ReminderCopyFormatter.format(
            reminder: full,
            locale: Locale(identifier: "en_US_POSIX"),
            calendar: cal
        )
        let lines = formatted.components(separatedBy: "\n")
        #expect(lines.count == 4)
        #expect(lines[0] == "Ship v1.0")
        #expect(lines[1] == "Verify entitlements")
        #expect(lines[3] == "https://example.com")

        let titleOnly = ReminderSnapshot(id: "r2", calendarId: "l1", title: "Buy milk")
        #expect(ReminderCopyFormatter.format(reminder: titleOnly) == "Buy milk")
    }
}
