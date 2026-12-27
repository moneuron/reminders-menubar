import RemindersCore
import SwiftUI

/// Single "..." menu popover containing multi-list filters, tag filters,
/// Group by list, Show completed, Reload, Settings, and Quit.
/// Native SwiftUI `.popover` stays open while toggling multiple checkboxes.
public struct OverflowMenuPopover: View {
    let store: any RemindersStoreProtocol
    let onReload: () -> Void
    let onOpenSettings: () -> Void
    let onQuit: () -> Void

    public var body: some View {
        let disambiguator = ListDisambiguator(lists: store.lists)

        VStack(alignment: .leading, spacing: 0) {
            // Lists section
            sectionHeader(
                title: "Lists",
                actionTitle: store.filter.selectedListIds != nil ? "All" : nil,
                action: { store.selectAllLists() }
            )

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(store.lists) { list in
                        let isSelected = store.filter.selectedListIds == nil
                            || (store.filter.selectedListIds?.contains(list.id) ?? false)
                        filterToggleRow(
                            isSelected: isSelected,
                            action: { store.toggleListFilter(listId: list.id) }
                        ) {
                            Circle()
                                .fill(list.color.swiftUIColor)
                                .frame(width: 8, height: 8)
                            Text(disambiguator.displayTitle(for: list))
                                .lineLimit(1)
                        }
                    }
                }
            }
            .frame(maxHeight: 160)

            // Tags section (only shown when tags exist)
            if !store.availableTags.isEmpty {
                Divider()
                    .padding(.vertical, 6)

                sectionHeader(
                    title: "Tags",
                    actionTitle: !store.filter.selectedTags.isEmpty ? "Clear" : nil,
                    action: { store.clearTagFilters() }
                )

                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(store.availableTags) { tag in
                            let isSelected = store.filter.selectedTags.contains(tag)
                            filterToggleRow(
                                isSelected: isSelected,
                                action: { store.toggleTagFilter(tag) }
                            ) {
                                Text("#\(tag.name)")
                                    .foregroundStyle(UITheme.tagPurple)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                .frame(maxHeight: 110)
            }

            Divider()
                .padding(.vertical, 6)

            // View toggles
            filterToggleRow(
                isSelected: store.filter.groupingMode == .list,
                action: {
                    let next: GroupingMode = store.filter.groupingMode == .list ? .schedule : .list
                    store.setGroupingMode(next)
                }
            ) {
                Image(systemName: "folder")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text("Group by list")
            }

            filterToggleRow(
                isSelected: store.filter.showCompleted,
                action: { store.setShowCompleted(!store.filter.showCompleted) }
            ) {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text("Show completed")
            }

            Divider()
                .padding(.vertical, 6)

            // Utility actions
            actionRow(title: "Reload Reminders", symbol: "arrow.clockwise", shortcut: "⌘R", action: onReload)
            actionRow(title: "Settings…", symbol: "gearshape", shortcut: "⌘,", action: onOpenSettings)
            actionRow(title: "Quit", symbol: "power", shortcut: "⌘Q", action: onQuit)
        }
        .padding(8)
        .frame(width: 230)
    }

    private func sectionHeader(
        title: String,
        actionTitle: String?,
        action: @escaping () -> Void
    ) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(.link)
                    .font(.system(size: 11))
            }
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 3)
    }

    private func filterToggleRow<LabelContent: View>(
        isSelected: Bool,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> LabelContent
    ) -> some View {
        OverflowHoverRow(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 14)
                    .opacity(isSelected ? 1 : 0)

                label()
                    .font(.system(size: 12.5))

                Spacer()
            }
        }
    }

    private func actionRow(
        title: String,
        symbol: String,
        shortcut: String,
        action: @escaping () -> Void
    ) -> some View {
        OverflowHoverRow(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(width: 14)

                Text(title)
                    .font(.system(size: 12.5))

                Spacer()

                Text(shortcut)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

private struct OverflowHoverRow<Content: View>: View {
    let action: () -> Void
    let content: Content

    @State private var isHovered = false

    init(action: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.action = action
        self.content = content()
    }

    var body: some View {
        Button(action: action) {
            content
                .padding(.horizontal, 6)
                .padding(.vertical, 4.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHovered ? UITheme.hoverBackground() : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
