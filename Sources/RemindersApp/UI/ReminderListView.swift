import RemindersCore
import SwiftUI

/// Renders grouped reminders without row dividers, without empty groups, without section counts,
/// and hides the section heading when only one group is visible.
/// Content-hugs up to `maxHeight`, then scrolls smoothly and shrinks back when items go away.
public struct ReminderListView: View {
    let sections: [ReminderSection]
    let showSectionHeaders: Bool
    let maxHeight: CGFloat
    let store: any RemindersStoreProtocol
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

    @State private var measuredContentHeight: CGFloat = 0

    private static let eagerLayoutRowThreshold = 25

    public var body: some View {
        let nonEmptySections = sections.filter { !$0.reminders.isEmpty }
        let shouldShowHeaders = showSectionHeaders && ReminderSectionBuilder.shouldShowHeaders(for: nonEmptySections)
        let disambiguator = ListDisambiguator(lists: store.lists)
        let rowCount = countVisibleRows(in: nonEmptySections)
        let useLazyStack = rowCount > Self.eagerLayoutRowThreshold

        let fallbackEstimate = CGFloat(rowCount) * 29
            + (shouldShowHeaders ? CGFloat(nonEmptySections.count) * 24 : 0)
            + 14
        let rawTargetHeight = useLazyStack
            ? maxHeight
            : (measuredContentHeight > 0 ? measuredContentHeight : fallbackEstimate)
        let effectiveHeight = max(28, min(ceil(rawTargetHeight), maxHeight))

        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                Group {
                    if useLazyStack {
                        LazyVStack(alignment: .leading, spacing: 1) {
                            sectionRowsContent(
                                nonEmptySections: nonEmptySections,
                                shouldShowHeaders: shouldShowHeaders,
                                disambiguator: disambiguator
                            )
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 1) {
                            sectionRowsContent(
                                nonEmptySections: nonEmptySections,
                                shouldShowHeaders: shouldShowHeaders,
                                disambiguator: disambiguator
                            )
                        }
                    }
                }
                .padding(.top, shouldShowHeaders ? 4 : 6)
                .padding(.bottom, 8)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newHeight in
                    let rounded = ceil(newHeight)
                    if abs(measuredContentHeight - rounded) >= 0.5 {
                        measuredContentHeight = rounded
                    }
                }
            }
            .frame(height: effectiveHeight)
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

    @ViewBuilder
    private func sectionRowsContent(
        nonEmptySections: [ReminderSection],
        shouldShowHeaders: Bool,
        disambiguator: ListDisambiguator
    ) -> some View {
        ForEach(Array(nonEmptySections.enumerated()), id: \.element.id) { sectionIndex, section in
            if shouldShowHeaders {
                sectionHeader(section, isFirst: sectionIndex == 0)
            }

            ForEach(section.reminders) { reminder in
                ReminderRowTreeView(
                    reminder: reminder,
                    depth: 0,
                    disambiguator: disambiguator,
                    store: store,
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

    private func sectionHeader(_ section: ReminderSection, isFirst: Bool) -> some View {
        Text(section.title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, UITheme.horizontalInset)
            .padding(.top, isFirst ? 6 : 11)
            .padding(.bottom, 3)
            .accessibilityAddTraits(.isHeader)
    }

    private func countVisibleRows(in sections: [ReminderSection]) -> Int {
        func count(_ item: ReminderSnapshot) -> Int {
            1 + item.subtasks.reduce(0) { $0 + count($1) }
        }
        return sections.reduce(0) { total, section in
            total + section.reminders.reduce(0) { $0 + count($1) }
        }
    }
}

/// Renders a reminder and any nested subtasks cleanly indented underneath.
private struct ReminderRowTreeView: View {
    let reminder: ReminderSnapshot
    let depth: Int
    let disambiguator: ListDisambiguator
    let store: any RemindersStoreProtocol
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
        .padding(.horizontal, UITheme.rowHighlightInset)
        .padding(.leading, CGFloat(min(depth, 2)) * 20)
        .id(reminder.id)

        ForEach(reminder.subtasks) { subtask in
            ReminderRowTreeView(
                reminder: subtask,
                depth: depth + 1,
                disambiguator: disambiguator,
                store: store,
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
