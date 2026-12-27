import Foundation
import RemindersCore
import Testing

@Suite("MenuBarPresentationBuilder")
struct MenuBarPresentationBuilderTests {
    private var fixedCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func date(year: Int, month: Int, day: Int, hour: Int = 0, minute: Int = 0) -> Date {
        let components = DateComponents(
            calendar: fixedCalendar,
            timeZone: fixedCalendar.timeZone,
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        )
        return fixedCalendar.date(from: components)!
    }

    @Test("iconOnly and iconAndCount respect Today+overdue rule and active list filters")
    func iconOnlyAndIconAndCount() {
        let now = date(year: 2026, month: 6, day: 15, hour: 12, minute: 0)
        let reminders = [
            ReminderSnapshot(
                id: "past",
                calendarId: "l1",
                title: "Past",
                dueDate: date(year: 2026, month: 6, day: 15, hour: 10),
                hasTime: true
            ),
            ReminderSnapshot(
                id: "today",
                calendarId: "l2",
                title: "Today untimed",
                dueDate: date(year: 2026, month: 6, day: 15),
                hasTime: false
            ),
            ReminderSnapshot(
                id: "future",
                calendarId: "l1",
                title: "Future",
                dueDate: date(year: 2026, month: 6, day: 18),
                hasTime: false
            ),
            ReminderSnapshot(
                id: "completed",
                calendarId: "l1",
                title: "Done",
                isCompleted: true,
                dueDate: date(year: 2026, month: 6, day: 15),
                hasTime: false
            ),
        ]

        let iconOnly = MenuBarPresentationBuilder.build(
            reminders: reminders,
            selectedListIds: nil,
            displayMode: .iconOnly,
            now: now,
            calendar: fixedCalendar
        )
        #expect(iconOnly.presentation.count == 0)
        #expect(iconOnly.presentation.buttonTitle == "")
        #expect(iconOnly.nextTransitionDate == nil)

        let unfilteredCount = MenuBarPresentationBuilder.build(
            reminders: reminders,
            selectedListIds: nil,
            displayMode: .iconAndCount,
            now: now,
            calendar: fixedCalendar
        )
        #expect(unfilteredCount.presentation.count == 2)
        #expect(unfilteredCount.presentation.buttonTitle == "2")
        #expect(unfilteredCount.nextTransitionDate != nil)

        let filteredCount = MenuBarPresentationBuilder.build(
            reminders: reminders,
            selectedListIds: ["l1"],
            displayMode: .iconAndCount,
            now: now,
            calendar: fixedCalendar
        )
        #expect(filteredCount.presentation.count == 1)
        #expect(filteredCount.presentation.buttonTitle == "1")
    }

    @Test("nextReminder shows nearest timed within 24h, grace Now, 22-char truncation, today fallback, and empty fallback")
    func nextReminderMode() {
        let now = date(year: 2026, month: 6, day: 15, hour: 12, minute: 0)

        let soonTimed = ReminderSnapshot(
            id: "soon",
            calendarId: "l1",
            title: "Standup meeting with engineering team",
            dueDate: date(year: 2026, month: 6, day: 15, hour: 12, minute: 10),
            hasTime: true
        )
        let graceTimed = ReminderSnapshot(
            id: "grace",
            calendarId: "l1",
            title: "Call dentist",
            dueDate: date(year: 2026, month: 6, day: 15, hour: 11, minute: 57),
            hasTime: true
        )
        let todayUntimed = ReminderSnapshot(
            id: "today",
            calendarId: "l1",
            title: "Buy milk",
            dueDate: date(year: 2026, month: 6, day: 15),
            hasTime: false
        )
        let farTimed = ReminderSnapshot(
            id: "far",
            calendarId: "l1",
            title: "Next week flight",
            dueDate: date(year: 2026, month: 6, day: 20, hour: 10, minute: 0),
            hasTime: true
        )

        // Future within 24h beats grace period and truncates at 22 chars
        let res1 = MenuBarPresentationBuilder.build(
            reminders: [graceTimed, soonTimed, todayUntimed],
            selectedListIds: nil,
            displayMode: .nextReminder,
            now: now,
            calendar: fixedCalendar
        )
        #expect(res1.presentation.previewText == "10m: Standup meeting with e…")
        #expect(res1.presentation.buttonTitle == "10m: Standup meeting with e…")
        #expect(res1.nextTransitionDate != nil)

        // Grace period shows "Now:" when no future timed reminder is within 24h
        let res2 = MenuBarPresentationBuilder.build(
            reminders: [graceTimed, todayUntimed],
            selectedListIds: nil,
            displayMode: .nextReminder,
            now: now,
            calendar: fixedCalendar
        )
        #expect(res2.presentation.previewText == "Now: Call dentist")
        #expect(res2.presentation.buttonTitle == "Now: Call dentist")

        // Today untimed fallback when no timed reminder in window
        let res3 = MenuBarPresentationBuilder.build(
            reminders: [todayUntimed],
            selectedListIds: nil,
            displayMode: .nextReminder,
            now: now,
            calendar: fixedCalendar
        )
        #expect(res3.presentation.previewText == "Today: Buy milk")
        #expect(res3.presentation.buttonTitle == "Today: Buy milk")

        // Beyond 24h with no today reminder shows empty title (icon only)
        let res4 = MenuBarPresentationBuilder.build(
            reminders: [farTimed],
            selectedListIds: nil,
            displayMode: .nextReminder,
            now: now,
            calendar: fixedCalendar
        )
        #expect(res4.presentation.previewText == nil)
        #expect(res4.presentation.buttonTitle == "")
    }
}
