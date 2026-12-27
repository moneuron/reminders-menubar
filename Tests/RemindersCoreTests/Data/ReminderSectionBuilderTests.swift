import Foundation
import RemindersCore
import Testing

@Suite("ReminderSectionBuilder")
struct ReminderSectionBuilderTests {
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

    @Test("Schedule mode groups Today (with overdue), Upcoming (ALL future dates), and Anytime with no empty groups")
    func scheduleGroupingAllDates() {
        let now = date(year: 2026, month: 6, day: 15, hour: 12, minute: 0)
        let list = ListDescriptor(id: "list-1", title: "Personal", isDefault: true)

        let overdueUntimed = ReminderSnapshot(
            id: "overdue-day",
            calendarId: "list-1",
            title: "Yesterday task",
            dueDate: date(year: 2026, month: 6, day: 14),
            hasTime: false
        )
        let overdueTimed = ReminderSnapshot(
            id: "overdue-time",
            calendarId: "list-1",
            title: "Morning call",
            dueDate: date(year: 2026, month: 6, day: 15, hour: 9),
            hasTime: true
        )
        let todayUntimed = ReminderSnapshot(
            id: "today-untimed",
            calendarId: "list-1",
            title: "Today untimed",
            dueDate: date(year: 2026, month: 6, day: 15),
            hasTime: false
        )
        let tomorrow = ReminderSnapshot(
            id: "tomorrow",
            calendarId: "list-1",
            title: "Tomorrow",
            dueDate: date(year: 2026, month: 6, day: 16),
            hasTime: false
        )
        let farFuture = ReminderSnapshot(
            id: "next-year",
            calendarId: "list-1",
            title: "Renew passport",
            dueDate: date(year: 2028, month: 1, day: 10),
            hasTime: false
        )
        let anytime = ReminderSnapshot(
            id: "anytime",
            calendarId: "list-1",
            title: "Someday",
            dueDate: nil
        )

        #expect(overdueUntimed.isOverdue(now: now, calendar: fixedCalendar))
        #expect(overdueTimed.isOverdue(now: now, calendar: fixedCalendar))
        #expect(!todayUntimed.isOverdue(now: now, calendar: fixedCalendar))

        let sections = ReminderSectionBuilder.buildSections(
            reminders: [farFuture, anytime, todayUntimed, overdueTimed, tomorrow, overdueUntimed],
            lists: [list],
            options: ReminderSectionBuilder.Options(),
            now: now,
            calendar: fixedCalendar
        )

        #expect(sections.map(\.id) == ["today", "upcoming", "anytime"])
        #expect(sections[0].reminders.map(\.id) == ["overdue-day", "today-untimed", "overdue-time"])
        #expect(sections[1].reminders.map(\.id) == ["tomorrow", "next-year"])
        #expect(sections[2].reminders.map(\.id) == ["anytime"])
    }

    @Test("Empty schedule groups are omitted")
    func omitsEmptyGroups() {
        let now = date(year: 2026, month: 6, day: 15, hour: 12)
        let list = ListDescriptor(id: "list-1", title: "Work")
        let anytimeOnly = ReminderSnapshot(id: "a1", calendarId: "list-1", title: "Read book")

        let sections = ReminderSectionBuilder.buildSections(
            reminders: [anytimeOnly],
            lists: [list],
            options: ReminderSectionBuilder.Options(),
            now: now,
            calendar: fixedCalendar
        )

        #expect(sections.count == 1)
        #expect(sections[0].kind == .anytime)
    }

    @Test("List mode groups by list ID and disambiguates same-name lists using sourceTitle")
    func listModeDisambiguatesSameNameLists() {
        let now = date(year: 2026, month: 6, day: 15, hour: 12)
        let icloudWork = ListDescriptor(id: "cal-a", title: "Work", sourceTitle: "iCloud")
        let exchangeWork = ListDescriptor(id: "cal-b", title: "Work", sourceTitle: "Exchange")
        let emptyList = ListDescriptor(id: "cal-c", title: "Empty", sourceTitle: "iCloud")

        let r1 = ReminderSnapshot(id: "r1", calendarId: "cal-a", title: "iCloud task")
        let r2 = ReminderSnapshot(id: "r2", calendarId: "cal-b", title: "Exchange task")

        let options = ReminderSectionBuilder.Options(
            filter: ReminderFilter(groupingMode: .list)
        )
        let sections = ReminderSectionBuilder.buildSections(
            reminders: [r1, r2],
            lists: [icloudWork, exchangeWork, emptyList],
            options: options,
            now: now,
            calendar: fixedCalendar
        )

        #expect(sections.map(\.id) == ["list-cal-a", "list-cal-b"])
        #expect(sections.map(\.title) == ["Work (iCloud)", "Work (Exchange)"])
    }

    @Test("Multi-list, multi-tag, and completed filters work together")
    func multiListTagAndCompletedFilters() {
        let now = date(year: 2026, month: 6, day: 15, hour: 12)
        let list1 = ListDescriptor(id: "l1", title: "Home")
        let list2 = ListDescriptor(id: "l2", title: "Work")

        let activeTagged = ReminderSnapshot(
            id: "r1",
            calendarId: "l1",
            title: "Buy milk",
            tags: [ReminderTag("Errands")]
        )
        let wrongList = ReminderSnapshot(
            id: "r2",
            calendarId: "l2",
            title: "Send invoice",
            tags: [ReminderTag("errands")]
        )
        let completedTagged = ReminderSnapshot(
            id: "r3",
            calendarId: "l1",
            title: "Done errand",
            isCompleted: true,
            completionDate: now,
            tags: [ReminderTag("errands")]
        )

        let filterWithoutCompleted = ReminderFilter(
            selectedListIds: ["l1"],
            selectedTags: [ReminderTag("errands")],
            showCompleted: false,
            groupingMode: .schedule
        )
        let sections1 = ReminderSectionBuilder.buildSections(
            reminders: [activeTagged, wrongList, completedTagged],
            lists: [list1, list2],
            options: ReminderSectionBuilder.Options(filter: filterWithoutCompleted),
            now: now,
            calendar: fixedCalendar
        )
        #expect(sections1.map(\.id) == ["anytime"])
        #expect(sections1[0].reminders.map(\.id) == ["r1"])

        var filterWithCompleted = filterWithoutCompleted
        filterWithCompleted.showCompleted = true
        let sections2 = ReminderSectionBuilder.buildSections(
            reminders: [activeTagged, wrongList, completedTagged],
            lists: [list1, list2],
            options: ReminderSectionBuilder.Options(filter: filterWithCompleted),
            now: now,
            calendar: fixedCalendar
        )
        #expect(sections2.map(\.id) == ["anytime", "completed"])
        #expect(sections2[1].reminders.map(\.id) == ["r3"])
    }

    @Test("Sorting respects due-date-on-top, flag+priority, and defaultOrder stably")
    func sortingOptionsAndStability() {
        let now = date(year: 2026, month: 6, day: 15, hour: 12)
        let list = ListDescriptor(id: "l1", title: "Tasks")

        let dated = ReminderSnapshot(
            id: "dated",
            calendarId: "l1",
            title: "Dated",
            dueDate: date(year: 2026, month: 6, day: 20),
            listOrderIndex: 10
        )
        let flagged = ReminderSnapshot(
            id: "flagged",
            calendarId: "l1",
            title: "Flagged",
            priority: .none,
            isFlagged: true,
            listOrderIndex: 5
        )
        let high = ReminderSnapshot(
            id: "high",
            calendarId: "l1",
            title: "High",
            priority: .high,
            listOrderIndex: 4
        )
        let normalFirst = ReminderSnapshot(
            id: "norm-1",
            calendarId: "l1",
            title: "Normal 1",
            listOrderIndex: 1
        )
        let normalSecond = ReminderSnapshot(
            id: "norm-2",
            calendarId: "l1",
            title: "Normal 2",
            listOrderIndex: 2
        )

        let options = ReminderSectionBuilder.Options(
            filter: ReminderFilter(groupingMode: .list),
            sortingOrder: .defaultOrder,
            showRemindersWithDueDateOnTop: true,
            sortRemindersByFlagAndPriority: true
        )
        let sections = ReminderSectionBuilder.buildSections(
            reminders: [normalSecond, high, dated, normalFirst, flagged],
            lists: [list],
            options: options,
            now: now,
            calendar: fixedCalendar
        )

        #expect(sections[0].reminders.map(\.id) == ["dated", "flagged", "high", "norm-1", "norm-2"])
    }
}
