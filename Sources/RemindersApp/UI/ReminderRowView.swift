import RemindersCore
import SwiftUI

/// Compact ~28 pt reminder row.
/// Visual rules:
/// - Shared 14 pt leading edge (6 pt list inset + 8 pt inner padding).
/// - Completion circle centered on the first line of the title (even for multi-line titles).
/// - List color ONLY on the completion circle, with tooltip & VoiceOver label.
/// - No row dividers; notes & external links live inside the inline editor when expanded.
public struct ReminderRowView: View {
    let reminder: ReminderSnapshot
    let list: ListDescriptor?
    let disambiguator: ListDisambiguator
    let isSubtask: Bool
    let store: any RemindersStoreProtocol
    let isSelected: Bool
    let isExpanded: Bool
    let isCopied: Bool
    let isTransparent: Bool
    let onSelect: () -> Void
    let onHoverChanged: (Bool) -> Void
    let onCopy: () -> Void
    let onRequestDelete: () -> Void
    let onCloseEditor: () -> Void
    let onEditorTextFocusChanged: (Bool) -> Void

    @State private var isHovered = false

    private var listColor: Color {
        (list?.color ?? .defaultBlue).swiftUIColor
    }

    private var listDisplayName: String {
        guard let list else { return "Reminders" }
        return disambiguator.displayTitle(for: list)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isExpanded {
                HStack(alignment: .top, spacing: UITheme.columnSpacing) {
                    completionCircleButton
                        .padding(.top, 9)
                        .padding(.leading, UITheme.rowInnerHorizontalPadding)

                    ReminderInlineEditorView(
                        reminder: reminder,
                        store: store,
                        disambiguator: disambiguator,
                        isCopied: isCopied,
                        onCopy: onCopy,
                        onRequestDelete: onRequestDelete,
                        onDone: onCloseEditor,
                        onTextFocusChanged: onEditorTextFocusChanged
                    )
                    .padding(.vertical, 8)
                    .padding(.trailing, UITheme.rowInnerHorizontalPadding)
                }
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(UITheme.expandedCardBackground(isTransparent: isTransparent))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(UITheme.cardBorder(), lineWidth: 0.5)
                )
                .padding(.vertical, 2)
            } else {
                compactRow
            }
        }
        .onHover { hovering in
            isHovered = hovering
            onHoverChanged(hovering)
        }
        .contextMenu {
            rowContextMenu
        }
    }

    // MARK: - Compact Unselected Row (~28 pt)

    private var compactRow: some View {
        HStack(alignment: .top, spacing: UITheme.columnSpacing) {
            completionCircleButton

            VStack(alignment: .leading, spacing: 2) {
                titleLine

                if hasSecondaryLine {
                    secondaryMetadataLine
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(reminder.isCompleted ? 0.5 : 1.0)
        }
        .padding(.horizontal, UITheme.rowInnerHorizontalPadding)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(rowBackgroundColor)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .accessibilityElement(children: .contain)
    }

    private var rowBackgroundColor: Color {
        if isSelected {
            return UITheme.selectedRowBackground()
        }
        if isHovered {
            return UITheme.hoverBackground()
        }
        return Color.clear
    }

    // MARK: - Completion Circle (ONLY place list color is used!)

    private var completionCircleButton: some View {
        let isChecked = reminder.isCompleted
        let circleSize: CGFloat = isSubtask ? 13 : 15.5

        return Button {
            Task {
                await store.toggleComplete(reminderId: reminder.id, includeSubtasks: !reminder.subtasks.isEmpty)
            }
        } label: {
            ZStack {
                if isChecked {
                    Circle()
                        .fill(listColor)
                        .frame(width: circleSize, height: circleSize)
                    Image(systemName: "checkmark")
                        .font(.system(size: isSubtask ? 7.5 : 8.5, weight: .bold))
                        .foregroundStyle(.white)
                } else {
                    Circle()
                        .strokeBorder(listColor, lineWidth: 1.4)
                        .frame(width: circleSize, height: circleSize)
                }
            }
            // Exact 16x16 box matches 13 pt first-line height (~16 pt), centering the circle on line 1.
            .frame(width: UITheme.leadingColumnWidth, height: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(listDisplayName)
        .accessibilityLabel("\(listDisplayName) list, \(isChecked ? "Completed" : "Incomplete")")
        .accessibilityHint("Toggle completion for \(reminder.title)")
    }

    // MARK: - Title & Quiet Metadata

    private var hasSecondaryLine: Bool {
        !reminder.tags.isEmpty || reminder.recurrence != .none
    }

    private var titleLine: some View {
        let now = Date()
        let overdue = !reminder.isCompleted && reminder.isOverdue(now: now)

        return HStack(alignment: .top, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if reminder.priority != .none {
                    Text(prioritySymbolText)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(UITheme.priorityRed)
                }

                Text(reminder.title)
                    .font(.system(size: isSubtask ? 12 : 13))
                    .strikethrough(reminder.isCompleted, color: .secondary)
                    .foregroundStyle(reminder.isCompleted ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if isCopied {
                Text("Copied")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(UITheme.successGreen)
                    .fixedSize()
                    .padding(.top, 1.5)
            } else {
                HStack(spacing: 4) {
                    if let dueDate = reminder.dueDate, !hasSecondaryLine {
                        Text(ReminderDateFormatter.relativeDescription(for: dueDate, hasTime: reminder.hasTime, now: now))
                            .font(.system(size: 11))
                            .foregroundStyle(overdue ? UITheme.overdueRed : (reminder.isUrgent ? UITheme.urgentPurple : .secondary))
                            .fixedSize()
                    }

                    if reminder.isFlagged {
                        Image(systemName: "flag.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(UITheme.flagOrange)
                            .accessibilityLabel("Flagged")
                    }
                }
                .padding(.top, 1.5)
            }
        }
    }

    private var secondaryMetadataLine: some View {
        let now = Date()
        let overdue = !reminder.isCompleted && reminder.isOverdue(now: now)

        return HStack(spacing: 5) {
            if let dueDate = reminder.dueDate {
                Text(ReminderDateFormatter.relativeDescription(for: dueDate, hasTime: reminder.hasTime, now: now))
                    .foregroundStyle(overdue ? UITheme.overdueRed : (reminder.isUrgent ? UITheme.urgentPurple : .secondary))
            }

            if reminder.recurrence != .none, let label = recurrenceShortLabel {
                HStack(spacing: 2) {
                    Image(systemName: "repeat")
                        .font(.system(size: 8.5))
                    Text(label)
                }
                .foregroundStyle(.secondary)
            }

            if !reminder.tags.isEmpty {
                Text(reminder.tags.prefix(3).map { "#\($0.name)" }.joined(separator: " "))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .font(.system(size: 10.5))
        .lineLimit(1)
        .truncationMode(.tail)
    }

    private var prioritySymbolText: String {
        switch reminder.priority {
        case .high: "!!!"
        case .medium: "!!"
        case .low: "!"
        case .none: ""
        }
    }

    private var recurrenceShortLabel: String? {
        switch reminder.recurrence {
        case .none: return nil
        case .custom: return reminder.recurrenceDescription ?? "Custom"
        default: return reminder.recurrence.displayTitle
        }
    }

    // MARK: - Context Menu

    @ViewBuilder
    private var rowContextMenu: some View {
        Button {
            onSelect()
        } label: {
            Label(isExpanded ? "Close Details" : "Edit Details", systemImage: "pencil")
        }

        Button {
            onCopy()
        } label: {
            Label("Copy Reminder", systemImage: "doc.on.doc")
        }

        Button {
            Task {
                await store.toggleComplete(reminderId: reminder.id, includeSubtasks: !reminder.subtasks.isEmpty)
            }
        } label: {
            Label(
                reminder.isCompleted ? "Mark Incomplete" : "Mark Completed",
                systemImage: reminder.isCompleted ? "circle" : "checkmark.circle"
            )
        }

        Divider()

        Menu {
            Button("Today") { setQuickDate(daysFromToday: 0) }
            Button("Tomorrow") { setQuickDate(daysFromToday: 1) }
            Button("Next Week") { setQuickDate(daysFromToday: 7) }
            if reminder.dueDate != nil {
                Divider()
                Button("Clear Date") {
                    Task { await store.setDueDate(nil, hasTime: false, reminderId: reminder.id) }
                }
            }
        } label: {
            Label("Due Date", systemImage: "calendar")
        }

        Menu {
            ForEach([ReminderPriority.high, .medium, .low, .none], id: \.self) { priority in
                Button {
                    Task { await store.setPriority(priority, reminderId: reminder.id) }
                } label: {
                    if reminder.priority == priority {
                        Label(priority.displayTitle, systemImage: "checkmark")
                    } else {
                        Text(priority.displayTitle)
                    }
                }
            }
        } label: {
            Label("Priority", systemImage: "exclamationmark.3")
        }

        Button {
            Task { await store.setFlagged(!reminder.isFlagged, reminderId: reminder.id) }
        } label: {
            Label(reminder.isFlagged ? "Remove Flag" : "Flag", systemImage: reminder.isFlagged ? "flag.slash" : "flag")
        }

        Button {
            Task { await store.setUrgent(!reminder.isUrgent, reminderId: reminder.id) }
        } label: {
            Label(reminder.isUrgent ? "Remove Urgent" : "Mark Urgent", systemImage: "alarm")
        }

        if reminder.subtasks.isEmpty {
            let writable = store.lists.filter(\.allowsContentModifications)
            if !writable.isEmpty {
                Menu {
                    ForEach(writable) { targetList in
                        Button {
                            guard targetList.id != reminder.calendarId else { return }
                            Task { await store.moveReminder(id: reminder.id, toListId: targetList.id) }
                        } label: {
                            if targetList.id == reminder.calendarId {
                                Label(disambiguator.displayTitle(for: targetList), systemImage: "checkmark")
                            } else {
                                Text(disambiguator.displayTitle(for: targetList))
                            }
                        }
                    }
                } label: {
                    Label("Move to List", systemImage: "folder")
                }
            }
        }

        Divider()

        Button(role: .destructive) {
            onRequestDelete()
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    private func setQuickDate(daysFromToday: Int) {
        let cal = Calendar.autoupdatingCurrent
        let targetDay = cal.date(byAdding: .day, value: daysFromToday, to: cal.startOfDay(for: Date())) ?? Date()
        var finalDate = targetDay
        if reminder.hasTime, let existing = reminder.dueDate {
            let timeComps = cal.dateComponents([.hour, .minute], from: existing)
            finalDate = cal.date(
                bySettingHour: timeComps.hour ?? 9,
                minute: timeComps.minute ?? 0,
                second: 0,
                of: targetDay
            ) ?? targetDay
        }
        Task {
            await store.setDueDate(finalDate, hasTime: reminder.hasTime, reminderId: reminder.id)
        }
    }
}
