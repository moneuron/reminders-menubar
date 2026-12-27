import RemindersCore
import SwiftUI

/// Renders grouped reminders without row dividers and without empty groups.
public struct ReminderListView: View {
    let sections: [ReminderSection]
    let showSectionHeaders: Bool
    let store: any RemindersStoreProtocol
    let preferences: any PreferencesStoreProtocol
    let selectedReminderId: String?
    let expandedReminderId: String?
    let copiedReminderId: String?
    let isTransparent: Bool
    let onSelect: (ReminderSnapshot) -> Void
    let onHoverChanged: (String, Bool) -> Void
    let onCopy: (ReminderSnapshot) -> Void
    let onRequestDelete: (ReminderSnapshot) -> Void
    let onCloseEditor: () -> Void
    let onEditorTextFocusChanged: (Bool) -> Void

    public var body: some View {
        let nonEmptySections = sections.filter { !$0.reminders.isEmpty }
        let disambiguator = ListDisambiguator(lists: store.lists)

        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(nonEmptySections) { section in
                        if showSectionHeaders {
                            sectionHeader(section)
                        }

                        ForEach(section.reminders) { reminder in
                            ReminderRowTreeView(
                                reminder: reminder,
                                depth: 0,
                                disambiguator: disambiguator,
                                store: store,
                                preferences: preferences,
                                selectedReminderId: selectedReminderId,
                                expandedReminderId: expandedReminderId,
                                copiedReminderId: copiedReminderId,
                                isTransparent: isTransparent,
                                onSelect: onSelect,
                                onHoverChanged: onHoverChanged,
                                onCopy: onCopy,
                                onRequestDelete: onRequestDelete,
                                onCloseEditor: onCloseEditor,
                                onEditorTextFocusChanged: onEditorTextFocusChanged
                            )
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 10)
            }
            .scrollIndicators(.automatic)
            .onChange(of: selectedReminderId) { _, newId in
                if let newId {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        proxy.scrollTo(newId, anchor: .center)
                    }
                }
            }
            .onChange(of: expandedReminderId) { _, newId in
                if let newId {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        proxy.scrollTo(newId, anchor: .center)
                    }
                }
            }
        }
    }

    private func sectionHeader(_ section: ReminderSection) -> some View {
        HStack(spacing: 6) {
            Text(section.title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text("\(section.reminders.count)")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.tertiary)

            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.top, 10)
        .padding(.bottom, 3)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Renders a reminder and any nested subtasks cleanly indented underneath.
private struct ReminderRowTreeView: View {
    let reminder: ReminderSnapshot
    let depth: Int
    let disambiguator: ListDisambiguator
    let store: any RemindersStoreProtocol
    let preferences: any PreferencesStoreProtocol
    let selectedReminderId: String?
    let expandedReminderId: String?
    let copiedReminderId: String?
    let isTransparent: Bool
    let onSelect: (ReminderSnapshot) -> Void
    let onHoverChanged: (String, Bool) -> Void
    let onCopy: (ReminderSnapshot) -> Void
    let onRequestDelete: (ReminderSnapshot) -> Void
    let onCloseEditor: () -> Void
    let onEditorTextFocusChanged: (Bool) -> Void

    var body: some View {
        ReminderRowView(
            reminder: reminder,
            list: store.list(for: reminder.calendarId),
            disambiguator: disambiguator,
            isSubtask: depth > 0,
            store: store,
            preferences: preferences,
            isSelected: selectedReminderId == reminder.id,
            isExpanded: expandedReminderId == reminder.id,
            isCopied: copiedReminderId == reminder.id,
            isTransparent: isTransparent,
            onSelect: { onSelect(reminder) },
            onHoverChanged: { onHoverChanged(reminder.id, $0) },
            onCopy: { onCopy(reminder) },
            onRequestDelete: { onRequestDelete(reminder) },
            onCloseEditor: onCloseEditor,
            onEditorTextFocusChanged: onEditorTextFocusChanged
        )
        .padding(.leading, CGFloat(min(depth, 2)) * 20)
        .id(reminder.id)

        ForEach(reminder.subtasks) { subtask in
            ReminderRowTreeView(
                reminder: subtask,
                depth: depth + 1,
                disambiguator: disambiguator,
                store: store,
                preferences: preferences,
                selectedReminderId: selectedReminderId,
                expandedReminderId: expandedReminderId,
                copiedReminderId: copiedReminderId,
                isTransparent: isTransparent,
                onSelect: onSelect,
                onHoverChanged: onHoverChanged,
                onCopy: onCopy,
                onRequestDelete: onRequestDelete,
                onCloseEditor: onCloseEditor,
                onEditorTextFocusChanged: onEditorTextFocusChanged
            )
        }
    }
}
