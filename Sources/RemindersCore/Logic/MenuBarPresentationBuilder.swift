import Foundation

public struct MenuBarPresentationBuilder: Sendable {
    public static let nowGracePeriod: TimeInterval = 5 * 60
    public static let previewLookahead: TimeInterval = 24 * 60 * 60
    public static let previewMaxLength: Int = 22

    public struct Result: Equatable, Sendable {
        public let presentation: MenuBarPresentation
        public let nextTransitionDate: Date?
    }

    public static func build(
        reminders: [ReminderSnapshot],
        selectedListIds: Set<String>?,
        displayMode: MenuBarDisplayMode,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Result {
        let incomplete = flattenIncomplete(reminders).filter { reminder in
            guard let selectedListIds else {
                return true
            }
            return selectedListIds.contains(reminder.calendarId)
        }

        switch displayMode {
        case .iconOnly:
            return Result(
                presentation: MenuBarPresentation(displayMode: .iconOnly, count: 0, previewText: nil),
                nextTransitionDate: nil
            )

        case .iconAndCount:
            let count = incomplete.count(where: { $0.isDueTodayOrOverdue(now: now, calendar: calendar) })
            let nextMidnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
            return Result(
                presentation: MenuBarPresentation(displayMode: .iconAndCount, count: count, previewText: nil),
                nextTransitionDate: nextMidnight
            )

        case .nextReminder:
            let count = incomplete.count(where: { $0.isDueTodayOrOverdue(now: now, calendar: calendar) })
            let previewText = computePreviewText(from: incomplete, now: now, calendar: calendar)
            let nextTransitionDate = computeNextTransitionDate(from: incomplete, now: now, calendar: calendar)
            return Result(
                presentation: MenuBarPresentation(
                    displayMode: .nextReminder,
                    count: count,
                    previewText: previewText
                ),
                nextTransitionDate: nextTransitionDate
            )
        }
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
        now: Date,
        calendar: Calendar
    ) -> String? {
        let candidate = findNearestTimedCandidate(in: reminders, now: now)
            ?? findTodayUntimedCandidate(in: reminders, now: now, calendar: calendar)

        guard let candidate, let dueDate = candidate.dueDate else {
            return nil
        }

        let title = truncateTitle(candidate.title, maxLength: previewMaxLength)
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
        now: Date
    ) -> ReminderSnapshot? {
        var bestFuture: (ReminderSnapshot, Date)?
        var bestGrace: (ReminderSnapshot, Date)?

        for reminder in reminders {
            guard reminder.hasTime, let dueDate = reminder.dueDate else { continue }
            let timeUntilDue = dueDate.timeIntervalSince(now)
            if timeUntilDue >= 0 {
                guard timeUntilDue <= previewLookahead else { continue }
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
        now: Date,
        calendar: Calendar
    ) -> ReminderSnapshot? {
        reminders.first { reminder in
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
        now: Date,
        calendar: Calendar
    ) -> Date? {
        var candidates: [Date] = []

        for reminder in reminders {
            guard reminder.hasTime, let dueDate = reminder.dueDate else { continue }
            let timeUntilDue = dueDate.timeIntervalSince(now)

            let windowEntry = dueDate.addingTimeInterval(-previewLookahead)
            if windowEntry > now {
                candidates.append(windowEntry)
            }
            if timeUntilDue > 0 {
                candidates.append(dueDate)
            }
            let graceExit = dueDate.addingTimeInterval(nowGracePeriod)
            if graceExit > now {
                candidates.append(graceExit)
            }
            if timeUntilDue > 0 && timeUntilDue <= previewLookahead {
                let totalMinutes = Int(ceil(timeUntilDue / 60))
                let nextLabelMinutes: Int
                if totalMinutes < 60 {
                    nextLabelMinutes = totalMinutes - 1
                } else {
                    let hours = totalMinutes / 60
                    nextLabelMinutes = hours * 60 - 1
                }
                let nextTick = dueDate.addingTimeInterval(Double(-nextLabelMinutes) * 60)
                if nextTick > now {
                    candidates.append(nextTick)
                }
            }
        }

        if let nextMidnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
           nextMidnight > now {
            candidates.append(nextMidnight)
        }

        return candidates.filter { $0 > now }.min()
    }
}
