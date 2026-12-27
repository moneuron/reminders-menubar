import Foundation

public struct MenuBarPresentationBuilder: Sendable {
    public static let nowGracePeriod: TimeInterval = 5 * 60

    public struct Configuration: Equatable, Sendable {
        public var icon: RmbIcon
        public var counterType: RmbMenuBarCounterType
        public var filterByCalendar: Bool
        public var hideIconWhenContentIsShown: Bool
        public var previewEnabled: Bool
        public var previewTimeAhead: RmbMenuBarPreviewTimeAhead
        public var previewMaxLength: Int
        public var hideCounterWhenPreviewIsShown: Bool
        public var previewShowTodayReminders: Bool

        public init(
            icon: RmbIcon = .defaultIcon,
            counterType: RmbMenuBarCounterType = .today,
            filterByCalendar: Bool = false,
            hideIconWhenContentIsShown: Bool = false,
            previewEnabled: Bool = false,
            previewTimeAhead: RmbMenuBarPreviewTimeAhead = .fifteenMinutes,
            previewMaxLength: Int = 10,
            hideCounterWhenPreviewIsShown: Bool = false,
            previewShowTodayReminders: Bool = false
        ) {
            self.icon = icon
            self.counterType = counterType
            self.filterByCalendar = filterByCalendar
            self.hideIconWhenContentIsShown = hideIconWhenContentIsShown
            self.previewEnabled = previewEnabled
            self.previewTimeAhead = previewTimeAhead
            self.previewMaxLength = previewMaxLength
            self.hideCounterWhenPreviewIsShown = hideCounterWhenPreviewIsShown
            self.previewShowTodayReminders = previewShowTodayReminders
        }
    }

    public struct Result: Equatable, Sendable {
        public let presentation: MenuBarPresentation
        public let nextTransitionDate: Date?
    }

    public static func build(
        reminders: [ReminderSnapshot],
        selectedListIds: Set<String>?,
        configuration: Configuration,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Result {
        let incomplete = flattenIncomplete(reminders).filter { reminder in
            guard configuration.filterByCalendar, let selectedListIds else {
                return true
            }
            return selectedListIds.contains(reminder.calendarId)
        }

        let count: Int
        switch configuration.counterType {
        case .due:
            count = incomplete.count(where: { $0.isOverdue(now: now, calendar: calendar) })
        case .today:
            count = incomplete.count(where: { $0.isDueTodayOrOverdue(now: now, calendar: calendar) })
        case .allReminders:
            count = incomplete.count
        case .disabled:
            count = 0
        }

        let previewText: String?
        let nextTransitionDate: Date?
        if configuration.previewEnabled {
            previewText = computePreviewText(
                from: incomplete,
                configuration: configuration,
                now: now,
                calendar: calendar
            )
            nextTransitionDate = computeNextTransitionDate(
                from: incomplete,
                configuration: configuration,
                now: now,
                calendar: calendar
            )
        } else {
            previewText = nil
            nextTransitionDate = computeCountTransitionDate(
                from: incomplete,
                counterType: configuration.counterType,
                now: now,
                calendar: calendar
            )
        }

        let presentation = MenuBarPresentation(
            count: count,
            previewText: previewText,
            icon: configuration.icon,
            hideIconWhenContentIsShown: configuration.hideIconWhenContentIsShown,
            hideCounterWhenPreviewIsShown: configuration.hideCounterWhenPreviewIsShown
        )

        return Result(presentation: presentation, nextTransitionDate: nextTransitionDate)
    }

    private static func flattenIncomplete(_ reminders: [ReminderSnapshot]) -> [ReminderSnapshot] {
        var result: [ReminderSnapshot] = []
        var seen = Set<String>()
        func visit(_ items: [ReminderSnapshot]) {
            for item in items {
                guard seen.insert(item.id).inserted else { continue }
                if !item.isCompleted {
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

    private static func computePreviewText(
        from reminders: [ReminderSnapshot],
        configuration: Configuration,
        now: Date,
        calendar: Calendar
    ) -> String? {
        let candidate = findNearestTimedCandidate(
            in: reminders,
            timeAhead: configuration.previewTimeAhead.timeInterval,
            now: now
        ) ?? findTodayUntimedCandidate(
            in: reminders,
            enabled: configuration.previewShowTodayReminders,
            now: now,
            calendar: calendar
        )

        guard let candidate, let dueDate = candidate.dueDate else {
            return nil
        }

        let title = truncateTitle(candidate.title, maxLength: configuration.previewMaxLength)
        let prefix: String
        if !candidate.hasTime {
            prefix = "Today"
        } else {
            let secondsUntilDue = dueDate.timeIntervalSince(now)
            if secondsUntilDue <= 0 {
                prefix = "Now"
            } else {
                prefix = formatTimePrefix(seconds: secondsUntilDue)
            }
        }
        return "\(prefix): \(title)"
    }

    private static func findNearestTimedCandidate(
        in reminders: [ReminderSnapshot],
        timeAhead: TimeInterval,
        now: Date
    ) -> ReminderSnapshot? {
        var bestFuture: (ReminderSnapshot, Date)?
        var bestGrace: (ReminderSnapshot, Date)?

        for reminder in reminders {
            guard reminder.hasTime, let dueDate = reminder.dueDate else { continue }
            let timeUntilDue = dueDate.timeIntervalSince(now)
            if timeUntilDue >= 0 {
                guard timeUntilDue <= timeAhead else { continue }
                if dueDate < (bestFuture?.1 ?? .distantFuture) {
                    bestFuture = (reminder, dueDate)
                }
            } else {
                guard (-timeUntilDue) <= nowGracePeriod else { continue }
                if dueDate > (bestGrace?.1 ?? .distantPast) {
                    bestGrace = (reminder, dueDate)
                }
            }
        }

        return (bestFuture ?? bestGrace)?.0
    }

    private static func findTodayUntimedCandidate(
        in reminders: [ReminderSnapshot],
        enabled: Bool,
        now: Date,
        calendar: Calendar
    ) -> ReminderSnapshot? {
        guard enabled else { return nil }
        return reminders.first { reminder in
            guard !reminder.hasTime, let dueDate = reminder.dueDate else { return false }
            return calendar.isDate(dueDate, inSameDayAs: now)
        }
    }

    private static func truncateTitle(_ title: String, maxLength: Int) -> String {
        let clampedMax = max(1, maxLength)
        guard title.count > clampedMax + 1 else {
            return title
        }
        let endIndex = title.index(title.startIndex, offsetBy: clampedMax)
        return String(title[..<endIndex]) + "…"
    }

    private static func formatTimePrefix(seconds: TimeInterval) -> String {
        let totalMinutes = Int(ceil(seconds / 60))
        if totalMinutes < 60 {
            return "\(totalMinutes)m"
        }
        let hours = totalMinutes / 60
        return "\(hours)h"
    }

    private static func computeNextTransitionDate(
        from reminders: [ReminderSnapshot],
        configuration: Configuration,
        now: Date,
        calendar: Calendar
    ) -> Date? {
        var candidates: [Date] = []
        let timeAhead = configuration.previewTimeAhead.timeInterval

        for reminder in reminders {
            guard reminder.hasTime, let dueDate = reminder.dueDate else { continue }
            let timeUntilDue = dueDate.timeIntervalSince(now)

            let windowEntry = dueDate.addingTimeInterval(-timeAhead)
            if timeAhead > 0 && windowEntry > now {
                candidates.append(windowEntry)
            }
            if timeUntilDue > 0 {
                candidates.append(dueDate)
            }
            let graceExit = dueDate.addingTimeInterval(nowGracePeriod)
            if graceExit > now {
                candidates.append(graceExit)
            }
            if timeUntilDue > 0 && timeUntilDue <= timeAhead {
                let totalMinutes = Int(ceil(timeUntilDue / 60))
                let nextLabelMinutes = totalMinutes - 1
                let nextTick = dueDate.addingTimeInterval(Double(-nextLabelMinutes) * 60)
                if nextTick > now {
                    candidates.append(nextTick)
                }
            }
        }

        if let countDate = computeCountTransitionDate(
            from: reminders,
            counterType: configuration.counterType,
            now: now,
            calendar: calendar
        ) {
            candidates.append(countDate)
        }

        return candidates.filter { $0 > now }.min()
    }

    private static func computeCountTransitionDate(
        from reminders: [ReminderSnapshot],
        counterType: RmbMenuBarCounterType,
        now: Date,
        calendar: Calendar
    ) -> Date? {
        switch counterType {
        case .due:
            return reminders
                .compactMap { reminder -> Date? in
                    guard let dueDate = reminder.dueDate else { return nil }
                    if reminder.hasTime {
                        return dueDate > now ? dueDate : nil
                    }
                    let nextDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: dueDate))
                    return (nextDay ?? .distantPast) > now ? nextDay : nil
                }
                .min()
        case .today:
            return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        case .allReminders, .disabled:
            return nil
        }
    }
}
