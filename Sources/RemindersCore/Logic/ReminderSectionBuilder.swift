import Foundation

public struct ReminderSectionBuilder: Sendable {
    /// Hide the group heading when there is only one non-empty section.
    public static func shouldShowHeaders(for sections: [ReminderSection]) -> Bool {
        sections.filter { !$0.reminders.isEmpty }.count > 1
    }

    public static func buildSections(
        reminders: [ReminderSnapshot],
        lists: [ListDescriptor],
        filter: ReminderFilter = ReminderFilter(),
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [ReminderSection] {
        let filtered = filterReminders(reminders, filter: filter)
        let incomplete = filtered.filter { !$0.isCompleted }
        let completed = filter.showCompleted
            ? sortCompleted(filtered.filter(\.isCompleted))
            : []

        var sections: [ReminderSection] = []

        switch filter.groupingMode {
        case .schedule:
            let todayItems = sortScheduleDated(
                incomplete.filter { $0.isDueTodayOrOverdue(now: now, calendar: calendar) }
            )
            let upcomingItems = sortScheduleDated(
                incomplete.filter { $0.isUpcoming(now: now, calendar: calendar) }
            )
            let anytimeItems = sortItems(
                incomplete.filter(\.isAnytime)
            )

            if !todayItems.isEmpty {
                sections.append(ReminderSection(
                    id: "today",
                    kind: .today,
                    title: "Today",
                    reminders: todayItems
                ))
            }
            if !upcomingItems.isEmpty {
                sections.append(ReminderSection(
                    id: "upcoming",
                    kind: .upcoming,
                    title: "Upcoming",
                    reminders: upcomingItems
                ))
            }
            if !anytimeItems.isEmpty {
                sections.append(ReminderSection(
                    id: "anytime",
                    kind: .anytime,
                    title: "Anytime",
                    reminders: anytimeItems
                ))
            }

        case .list:
            let titleCounts = Dictionary(grouping: lists, by: { $0.title.lowercased() }).mapValues(\.count)
            let grouped = Dictionary(grouping: incomplete, by: \.calendarId)

            for list in lists {
                guard let listItems = grouped[list.id], !listItems.isEmpty else {
                    continue
                }
                let sorted = sortItems(listItems)
                let hasDuplicateTitle = (titleCounts[list.title.lowercased()] ?? 0) > 1
                sections.append(ReminderSection(
                    id: "list-\(list.id)",
                    kind: .list(list),
                    title: list.displayTitle(includingSource: hasDuplicateTitle),
                    list: list,
                    reminders: sorted
                ))
            }
        }

        if !completed.isEmpty {
            sections.append(ReminderSection(
                id: "completed",
                kind: .completed,
                title: "Completed",
                reminders: completed
            ))
        }

        return sections
    }

    // MARK: - Filtering

    private static func filterReminders(
        _ reminders: [ReminderSnapshot],
        filter: ReminderFilter
    ) -> [ReminderSnapshot] {
        reminders.compactMap { reminder in
            if let selectedListIds = filter.selectedListIds,
               !selectedListIds.contains(reminder.calendarId) {
                return nil
            }
            if !filter.showCompleted && reminder.isCompleted {
                return nil
            }
            if !filter.selectedTags.isEmpty {
                let reminderTagSet = Set(reminder.tags)
                let matchingSubtasks = reminder.subtasks.filter { subtask in
                    (filter.showCompleted || !subtask.isCompleted)
                        && !filter.selectedTags.isDisjoint(with: subtask.tags)
                }
                if filter.selectedTags.isDisjoint(with: reminderTagSet) && matchingSubtasks.isEmpty {
                    return nil
                }
            }

            let visibleSubtasks = reminder.subtasks.filter { subtask in
                filter.showCompleted || !subtask.isCompleted
            }
            if visibleSubtasks.count == reminder.subtasks.count {
                return reminder
            }
            return ReminderSnapshot(
                id: reminder.id,
                calendarId: reminder.calendarId,
                title: reminder.title,
                notes: reminder.notes,
                isCompleted: reminder.isCompleted,
                completionDate: reminder.completionDate,
                dueDate: reminder.dueDate,
                hasTime: reminder.hasTime,
                priority: reminder.priority,
                isFlagged: reminder.isFlagged,
                isUrgent: reminder.isUrgent,
                tags: reminder.tags,
                recurrence: reminder.recurrence,
                recurrenceDescription: reminder.recurrenceDescription,
                externalLinks: reminder.externalLinks,
                parentId: reminder.parentId,
                subtasks: visibleSubtasks,
                creationDate: reminder.creationDate,
                lastModifiedDate: reminder.lastModifiedDate,
                listOrderIndex: reminder.listOrderIndex
            )
        }
    }

    // MARK: - Sorting (stable, deterministic: due dates on top, flag+priority, oldest first)

    private static func sortScheduleDated(_ reminders: [ReminderSnapshot]) -> [ReminderSnapshot] {
        reminders
            .map(sortingSubtasks(of:))
            .sorted { lhs, rhs in
                let lhsDate = lhs.dueDate ?? .distantFuture
                let rhsDate = rhs.dueDate ?? .distantFuture
                if lhsDate != rhsDate {
                    return lhsDate < rhsDate
                }
                return compareByTierAndOldestFirst(lhs, rhs)
            }
    }

    public static func sortItems(_ reminders: [ReminderSnapshot]) -> [ReminderSnapshot] {
        let withSortedSubtasks = reminders.map(sortingSubtasks(of:))
        let dated = withSortedSubtasks.filter(\.hasDueDate).sorted { lhs, rhs in
            let lhsDate = lhs.dueDate ?? .distantFuture
            let rhsDate = rhs.dueDate ?? .distantFuture
            if lhsDate != rhsDate {
                return lhsDate < rhsDate
            }
            return compareByTierAndOldestFirst(lhs, rhs)
        }
        let undated = withSortedSubtasks.filter(\.isAnytime).sorted { lhs, rhs in
            compareByTierAndOldestFirst(lhs, rhs)
        }
        return dated + undated
    }

    private static func sortingSubtasks(of reminder: ReminderSnapshot) -> ReminderSnapshot {
        guard !reminder.subtasks.isEmpty else { return reminder }
        let sortedSubtasks = sortItems(reminder.subtasks)
        return ReminderSnapshot(
            id: reminder.id,
            calendarId: reminder.calendarId,
            title: reminder.title,
            notes: reminder.notes,
            isCompleted: reminder.isCompleted,
            completionDate: reminder.completionDate,
            dueDate: reminder.dueDate,
            hasTime: reminder.hasTime,
            priority: reminder.priority,
            isFlagged: reminder.isFlagged,
            isUrgent: reminder.isUrgent,
            tags: reminder.tags,
            recurrence: reminder.recurrence,
            recurrenceDescription: reminder.recurrenceDescription,
            externalLinks: reminder.externalLinks,
            parentId: reminder.parentId,
            subtasks: sortedSubtasks,
            creationDate: reminder.creationDate,
            lastModifiedDate: reminder.lastModifiedDate,
            listOrderIndex: reminder.listOrderIndex
        )
    }

    private static func compareByTierAndOldestFirst(
        _ lhs: ReminderSnapshot,
        _ rhs: ReminderSnapshot
    ) -> Bool {
        if lhs.isFlagged != rhs.isFlagged {
            return lhs.isFlagged
        }
        if lhs.priority.sortRank != rhs.priority.sortRank {
            return lhs.priority.sortRank > rhs.priority.sortRank
        }
        let lhsDate = lhs.completionDate ?? lhs.creationDate ?? .distantPast
        let rhsDate = rhs.completionDate ?? rhs.creationDate ?? .distantPast
        if lhsDate != rhsDate {
            return lhsDate < rhsDate
        }
        return lhs.id < rhs.id
    }

    private static func sortCompleted(_ reminders: [ReminderSnapshot]) -> [ReminderSnapshot] {
        reminders.sorted { lhs, rhs in
            let lhsDate = lhs.completionDate ?? lhs.lastModifiedDate ?? .distantPast
            let rhsDate = rhs.completionDate ?? rhs.lastModifiedDate ?? .distantPast
            if lhsDate != rhsDate {
                return lhsDate > rhsDate
            }
            return lhs.id < rhs.id
        }
    }
}
