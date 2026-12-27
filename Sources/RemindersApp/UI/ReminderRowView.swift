import RemindersCore
import SwiftUI

/// Single reminder row.
/// Visual rule: list color appears ONLY on the completion circle, with tooltip & VoiceOver label.
/// Selecting/clicking expands inline details & editing right inside the row.
public struct ReminderRowView: View {
    let reminder: ReminderSnapshot
    let list: ListDescriptor?
    let disambiguator: ListDisambiguator
    let isSubtask: Bool
    let store: any RemindersStoreProtocol
    let preferences: any PreferencesStoreProtocol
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
    @State private var isPendingCompletion = false
    @State private var completionTask: Task<Void, Never>?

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
                HStack(alignment: .top, spacing: 8) {
                    completionCircleButton
                        .padding(.top, 10)
                        .padding(.leading, 8)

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
                    .padding(.trailing, 8)
                }
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(UITheme.expandedCardBackground(isTransparent: isTransparent))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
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
        .onDisappear {
            if isPendingCompletion && !reminder.isCompleted {
                completionTask?.cancel()
                completionTask = nil
                isPendingCompletion = false
                Task {
                    await store.toggleComplete(reminderId: reminder.id, includeSubtasks: !reminder.subtasks.isEmpty)
                }
            }
        }
        .contextMenu {
            rowContextMenu
        }
    }

    // MARK: - Compact Unselected Row

    private var compactRow: some View {
        HStack(alignment: .top, spacing: 8) {
            completionCircleButton
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                titleLine

                if preferences.showNotesInReminderItem,
                   let notes = reminder.notes,
                   !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(notes)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                }

                if hasMetadataRow {
                    metadataRow
                }

                if preferences.showExternalLinksInReminderItem, !reminder.externalLinks.isEmpty {
                    compactLinksRow
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(isPendingCompletion || reminder.isCompleted ? 0.55 : 1.0)
            .animation(.easeInOut(duration: 0.15), value: isPendingCompletion)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(rowBackgroundColor)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            guard !isPendingCompletion else { return }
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
        let isChecked = reminder.isCompleted || isPendingCompletion
        let circleSize: CGFloat = isSubtask ? 13 : 15

        return Button {
            handleCompletionTap()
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
                        .strokeBorder(listColor, lineWidth: 1.5)
                        .frame(width: circleSize, height: circleSize)
                }
            }
            .frame(width: 18, height: 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(listDisplayName)
        .accessibilityLabel("\(listDisplayName) list, \(isChecked ? "Completed" : "Incomplete")")
        .accessibilityHint("Toggle completion for \(reminder.title)")
    }

    private func handleCompletionTap() {
        if isPendingCompletion {
            completionTask?.cancel()
            completionTask = nil
            withAnimation(.easeOut(duration: 0.12)) {
                isPendingCompletion = false
            }
            return
        }

        if reminder.isCompleted || !preferences.completionAnimationEnabled {
            Task {
                await store.toggleComplete(reminderId: reminder.id, includeSubtasks: !reminder.subtasks.isEmpty)
            }
            return
        }

        withAnimation(.easeOut(duration: 0.14)) {
            isPendingCompletion = true
        }
        completionTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            isPendingCompletion = false
            await store.toggleComplete(reminderId: reminder.id, includeSubtasks: !reminder.subtasks.isEmpty)
        }
    }

    // MARK: - Title & Metadata

    private var titleLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if reminder.priority != .none {
                Text(prioritySymbolText)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(UITheme.priorityRed)
            }

            Text(reminder.title)
                .font(.system(size: isSubtask ? 12 : 12.5))
                .strikethrough(reminder.isCompleted, color: .secondary)
                .foregroundStyle(reminder.isCompleted ? .secondary : .primary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            if isCopied {
                HStack(spacing: 2) {
                    Image(systemName: "checkmark")
                    Text("Copied")
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(UITheme.successGreen)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Capsule().fill(UITheme.successGreen.opacity(0.14)))
                .fixedSize()
                .transition(.opacity)
            } else if reminder.isFlagged {
                Image(systemName: "flag.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(UITheme.flagOrange)
                    .accessibilityLabel("Flagged")
            }
        }
    }

    private var prioritySymbolText: String {
        switch reminder.priority {
        case .high: "!!!"
        case .medium: "!!"
        case .low: "!"
        case .none: ""
        }
    }

    private var hasMetadataRow: Bool {
        reminder.dueDate != nil || !reminder.tags.isEmpty || reminder.isUrgent
    }

    private var metadataRow: some View {
        let now = Date()
        let overdue = !reminder.isCompleted && reminder.isOverdue(now: now)

        return HStack(spacing: 6) {
            if let dueDate = reminder.dueDate {
                HStack(spacing: 3) {
                    Image(systemName: reminder.isUrgent ? "alarm" : "calendar")
                        .font(.system(size: 9.5))
                    Text(ReminderDateFormatter.relativeDescription(for: dueDate, hasTime: reminder.hasTime, now: now))
                        .font(.system(size: 11))
                }
                .foregroundStyle(overdue ? UITheme.overdueRed : (reminder.isUrgent ? UITheme.urgentPurple : .secondary))

                if reminder.recurrence != .none {
                    HStack(spacing: 2) {
                        Image(systemName: "repeat")
                            .font(.system(size: 9))
                        if let label = recurrenceShortLabel {
                            Text(label)
                                .font(.system(size: 10.5))
                        }
                    }
                    .foregroundStyle(.secondary)
                }
            }

            if !reminder.tags.isEmpty {
                HStack(spacing: 4) {
                    ForEach(reminder.tags.prefix(3)) { tag in
                        Text("#\(tag.name)")
                            .font(.system(size: 10))
                            .foregroundStyle(UITheme.tagPurple)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: 4).fill(UITheme.tagPurple.opacity(0.10)))
                    }
                    if reminder.tags.count > 3 {
                        Text("+\(reminder.tags.count - 3)")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer(minLength: 0)
        }
    }

    private var recurrenceShortLabel: String? {
        switch reminder.recurrence {
        case .none: return nil
        case .custom: return reminder.recurrenceDescription
        default: return reminder.recurrence.displayTitle
        }
    }

    private var compactLinksRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(reminder.externalLinks) { link in
                    Link(destination: link.url) {
                        HStack(spacing: 3) {
                            Image(systemName: linkIcon(for: link.source))
                                .font(.system(size: 9.5))
                            Text(ReminderDateFormatter.displayHost(for: link.url))
                                .font(.system(size: 10.5))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.06)))
                    }
                }
            }
        }
    }

    private func linkIcon(for source: ExternalLink.Source) -> String {
        switch source {
        case .attached: "safari"
        case .mail: "envelope"
        case .text: "link"
        }
    }

    // MARK: - Context Menu (Mouse parity for every quick action)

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
            Button("Today") {
                setQuickDate(daysFromToday: 0)
            }
            Button("Tomorrow") {
                setQuickDate(daysFromToday: 1)
            }
            Button("Next Week") {
                setQuickDate(daysFromToday: 7)
            }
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
