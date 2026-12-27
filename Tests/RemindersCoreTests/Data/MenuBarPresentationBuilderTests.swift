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

    @Test("Computes due, today, allReminders, and disabled counters respecting calendar filter")
    func counterTypesAndCalendarFilter() {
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
                calendarId: "l1",
                title: "Today untimed",
                dueDate: date(year: 2026, month: 6, day: 15),
                hasTime: false
            ),
            ReminderSnapshot(
                id: "future",
                calendarId: "l2",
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

        let due = MenuBarPresentationBuilder.build(
            reminders: reminders,
            selectedListIds: nil,
            configuration: .init(counterType: .due),
            now: now,
            calendar: fixedCalendar
        )
        #expect(due.presentation.count == 1)

        let today = MenuBarPresentationBuilder.build(
            reminders: reminders,
            selectedListIds: nil,
            configuration: .init(counterType: .today),
            now: now,
            calendar: fixedCalendar
        )
        #expect(today.presentation.count == 2)

        let allUnfiltered = MenuBarPresentationBuilder.build(
            reminders: reminders,
            selectedListIds: ["l1"],
            configuration: .init(counterType: .allReminders, filterByCalendar: false),
            now: now,
            calendar: fixedCalendar
        )
        #expect(allUnfiltered.presentation.count == 3)

        let allFiltered = MenuBarPresentationBuilder.build(
            reminders: reminders,
            selectedListIds: ["l1"],
            configuration: .init(counterType: .allReminders, filterByCalendar: true),
            now: now,
            calendar: fixedCalendar
        )
        #expect(allFiltered.presentation.count == 2)

        let disabled = MenuBarPresentationBuilder.build(
            reminders: reminders,
            selectedListIds: nil,
            configuration: .init(counterType: .disabled),
            now: now,
            calendar: fixedCalendar
        )
        #expect(disabled.presentation.count == 0)
        #expect(disabled.presentation.buttonTitle == "")
    }

    @Test("Computes timed countdown, grace-period Now, truncation, and today fallback preview")
    func previewFormattingAndPriority() {
        let now = date(year: 2026, month: 6, day: 15, hour: 12, minute: 0)

        let soonTimed = ReminderSnapshot(
            id: "soon",
            calendarId: "l1",
            title: "Standup meeting with engineering",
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

        // Future within timeAhead beats grace period and truncates to maxLength
        let res1 = MenuBarPresentationBuilder.build(
            reminders: [graceTimed, soonTimed, todayUntimed],
            selectedListIds: nil,
            configuration: .init(
                counterType: .today,
                previewEnabled: true,
                previewTimeAhead: .fifteenMinutes,
                previewMaxLength: 10,
                hideCounterWhenPreviewIsShown: false
            ),
            now: now,
            calendar: fixedCalendar
        )
        #expect(res1.presentation.previewText == "10m: Standup me…")
        #expect(res1.presentation.buttonTitle == "3 · 10m: Standup me…")
        #expect(res1.nextTransitionDate != nil)

        // Grace period shows "Now:" when no future candidate is in window
        let res2 = MenuBarPresentationBuilder.build(
            reminders: [graceTimed, todayUntimed],
            selectedListIds: nil,
            configuration: .init(
                counterType: .today,
                hideIconWhenContentIsShown: true,
                previewEnabled: true,
                previewTimeAhead: .fifteenMinutes,
                previewMaxLength: 20,
                hideCounterWhenPreviewIsShown: true
            ),
            now: now,
            calendar: fixedCalendar
        )
        #expect(res2.presentation.previewText == "Now: Call dentist")
        #expect(res2.presentation.buttonTitle == "Now: Call dentist")
        #expect(res2.presentation.shouldShowIcon == false)

        // Untimed today fallback when enabled
        let res3 = MenuBarPresentationBuilder.build(
            reminders: [todayUntimed],
            selectedListIds: nil,
            configuration: .init(
                counterType: .disabled,
                previewEnabled: true,
                previewMaxLength: 10,
                previewShowTodayReminders: true
            ),
            now: now,
            calendar: fixedCalendar
        )
        #expect(res3.presentation.previewText == "Today: Buy milk")
    }
}
