import AppKit
import RemindersCore
import SwiftUI

public enum UnifiedInputKeyCommand: Equatable, Sendable {
    case returnKey
    case escape
    case arrowDown
    case arrowUp
    case tab
}

/// Top unified input bar: one field to add and search, with live token highlighting,
/// parsed metadata preview pills, Return action hint, and autocomplete dropdown.
public struct UnifiedInputFieldView: View {
    @Binding var text: String
    let highlightedSpans: [UIHighlightSpan]
    let parsedDraft: UIParsedDraft
    let lists: [ListDescriptor]
    let defaultListId: String?
    let hasSelectedMatch: Bool
    let isTransparent: Bool
    let programmaticRevision: UInt64
    let programmaticCursorUTF16: Int?
    let focusTrigger: UUID
    let selectAllOnFocus: Bool
    let autocompleteSuggestions: [UIAutocompleteSuggestion]
    let selectedAutocompleteIndex: Int?
    let onCursorChange: (Int) -> Void
    let onKeyCommand: (UnifiedInputKeyCommand) -> Bool
    let onSelectAutocomplete: (Int) -> Void
    let onClearText: () -> Void
    let onHasTextSelectionChange: (Bool) -> Void
    let onFocusChange: (Bool) -> Void

    @State private var dynamicHeight: CGFloat = 20

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            inputFieldContainer

            if !autocompleteSuggestions.isEmpty {
                AutocompleteDropdownView(
                    suggestions: autocompleteSuggestions,
                    selectedIndex: selectedAutocompleteIndex,
                    isTransparent: isTransparent,
                    onSelect: onSelectAutocomplete
                )
            } else if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ParsedDraftChipsBar(
                    parsedDraft: parsedDraft,
                    lists: lists,
                    defaultListId: defaultListId,
                    hasSelectedMatch: hasSelectedMatch
                )
            }
        }
    }

    private var inputFieldContainer: some View {
        HStack(alignment: .center, spacing: 6) {
            Image(systemName: hasSelectedMatch ? "magnifyingglass" : "plus.circle")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            HighlightedInputTextView(
                text: $text,
                placeholder: "Add or search reminders…",
                highlightedSpans: highlightedSpans,
                dynamicHeight: $dynamicHeight,
                programmaticRevision: programmaticRevision,
                programmaticCursorUTF16: programmaticCursorUTF16,
                focusTrigger: focusTrigger,
                selectAllOnFocus: selectAllOnFocus,
                hasAutocompleteSuggestions: !autocompleteSuggestions.isEmpty,
                onCursorChange: onCursorChange,
                onKeyCommand: onKeyCommand,
                onHasTextSelectionChange: onHasTextSelectionChange,
                onFocusChange: onFocusChange
            )
            .frame(height: dynamicHeight)

            if !text.isEmpty {
                Button(action: onClearText) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Clear input (Esc)")
                .accessibilityLabel("Clear input")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(UITheme.inputBackground(isTransparent: isTransparent))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
    }
}

// MARK: - Parsed Draft Preview Pills + Return Cue

private struct ParsedDraftChipsBar: View {
    let parsedDraft: UIParsedDraft
    let lists: [ListDescriptor]
    let defaultListId: String?
    let hasSelectedMatch: Bool

    var body: some View {
        HStack(spacing: 5) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    if let targetList = resolvedList {
                        let disambiguator = ListDisambiguator(lists: lists)
                        chipLabel {
                            Circle()
                                .fill(targetList.color.swiftUIColor)
                                .frame(width: 6, height: 6)
                            Text(disambiguator.displayTitle(for: targetList))
                        }
                    }

                    if let dueDate = parsedDraft.dueDate {
                        chipLabel(tint: UITheme.dateBlue) {
                            Image(systemName: parsedDraft.isUrgent ? "alarm" : "calendar")
                            Text(ReminderDateFormatter.relativeDescription(for: dueDate, hasTime: parsedDraft.hasTime))
                        }
                    }

                    if parsedDraft.recurrence != .none {
                        chipLabel(tint: UITheme.recurrenceTeal) {
                            Image(systemName: "repeat")
                            Text(parsedDraft.recurrence.displayTitle)
                        }
                    }

                    if parsedDraft.priority != .none {
                        chipLabel(tint: UITheme.priorityRed) {
                            Text(priorityIndicator(for: parsedDraft.priority))
                            Text(parsedDraft.priority.displayTitle)
                        }
                    }

                    if parsedDraft.isFlagged {
                        chipLabel(tint: UITheme.flagOrange) {
                            Image(systemName: "flag.fill")
                            Text("Flagged")
                        }
                    }

                    if parsedDraft.isUrgent {
                        chipLabel(tint: UITheme.urgentPurple) {
                            Image(systemName: "alarm.fill")
                            Text("Urgent")
                        }
                    }

                    ForEach(parsedDraft.tags) { tag in
                        chipLabel(tint: UITheme.tagPurple) {
                            Text("#\(tag.name)")
                        }
                    }
                }
            }

            Spacer(minLength: 4)

            returnActionBadge
        }
    }

    private var resolvedList: ListDescriptor? {
        if let explicitId = parsedDraft.listId {
            return lists.first(where: { $0.id == explicitId })
        }
        if !hasSelectedMatch, parsedDraft.canCreate, let fallbackId = defaultListId {
            return lists.first(where: { $0.id == fallbackId })
        }
        return nil
    }

    @ViewBuilder
    private var returnActionBadge: some View {
        if hasSelectedMatch {
            HStack(spacing: 3) {
                Text("⏎")
                Text("Edit")
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.primary.opacity(0.07)))
            .fixedSize()
        } else if parsedDraft.canCreate {
            HStack(spacing: 3) {
                Text("⏎")
                Text("Add")
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
            .fixedSize()
        }
    }

    private func chipLabel<Content: View>(
        tint: Color = .secondary,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 3) {
            content()
        }
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            Capsule()
                .fill(tint == .secondary ? Color.primary.opacity(0.06) : tint.opacity(0.12))
        )
        .fixedSize()
    }

    private func priorityIndicator(for priority: ReminderPriority) -> String {
        switch priority {
        case .high: "!!!"
        case .medium: "!!"
        case .low: "!"
        case .none: ""
        }
    }
}

// MARK: - Autocomplete Dropdown

private struct AutocompleteDropdownView: View {
    let suggestions: [UIAutocompleteSuggestion]
    let selectedIndex: Int?
    let isTransparent: Bool
    let onSelect: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(suggestions.prefix(6).enumerated()), id: \.element.id) { index, suggestion in
                let isSelected = selectedIndex == index
                Button {
                    onSelect(index)
                } label: {
                    HStack(spacing: 7) {
                        if let color = suggestion.listColor {
                            Circle()
                                .fill(color.swiftUIColor)
                                .frame(width: 8, height: 8)
                        } else if suggestion.isTag {
                            Image(systemName: "number")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(isSelected ? .white : UITheme.tagPurple)
                        }

                        Text(suggestion.displayTitle)
                            .font(.system(size: 12))
                            .lineLimit(1)

                        if let subtitle = suggestion.subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 11))
                                .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                                .lineLimit(1)
                        }

                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isSelected ? Color.accentColor : Color.clear)
                    )
                    .foregroundStyle(isSelected ? .white : .primary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(UITheme.expandedCardBackground(isTransparent: isTransparent))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(UITheme.cardBorder(), lineWidth: 0.5)
        )
    }
}

// MARK: - AppKit Highlighted Text View (Fixes Focused Programmatic Clear & IME Safety)

private struct HighlightedInputTextView: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let highlightedSpans: [UIHighlightSpan]
    @Binding var dynamicHeight: CGFloat
    let programmaticRevision: UInt64
    let programmaticCursorUTF16: Int?
    let focusTrigger: UUID
    let selectAllOnFocus: Bool
    let hasAutocompleteSuggestions: Bool
    let onCursorChange: (Int) -> Void
    let onKeyCommand: (UnifiedInputKeyCommand) -> Bool
    let onHasTextSelectionChange: (Bool) -> Void
    let onFocusChange: (Bool) -> Void

    private static let textFont = NSFont.systemFont(ofSize: 13)
    private static let maxLines = 2

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = SafeGeometryScrollView(frame: NSRect(x: 0, y: 0, width: 220, height: 20))
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = UnifiedInputNSTextView(frame: NSRect(x: 0, y: 0, width: 220, height: 20))
        textView.minSize = NSSize(width: 0, height: 18)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: 220, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true

        textView.placeholder = placeholder
        textView.font = Self.textFont
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.textContainerInset = NSSize(width: 0, height: 1)
        textView.textContainer?.lineFragmentPadding = 1
        textView.delegate = context.coordinator
        textView.onFocusChanged = { isFocused in
            context.coordinator.parent.onFocusChange(isFocused)
        }

        scrollView.documentView = textView

        context.coordinator.lastProgrammaticRevision = programmaticRevision
        context.coordinator.lastFocusTrigger = focusTrigger
        textView.shouldFocusOnMoveToWindow = true
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? UnifiedInputNSTextView else {
            return
        }

        context.coordinator.parent = self
        textView.placeholder = placeholder

        let revisionChanged = programmaticRevision != context.coordinator.lastProgrammaticRevision
        if revisionChanged {
            context.coordinator.lastProgrammaticRevision = programmaticRevision
        }

        // Never clobber active IME composition
        if !textView.hasMarkedText() {
            if revisionChanged {
                // Programmatic clear or autocomplete insertion MUST update even when focused!
                let targetCursor = programmaticCursorUTF16 ?? (text as NSString).length
                let clamped = min(max(targetCursor, 0), (text as NSString).length)
                context.coordinator.isApplyingProgrammaticUpdate = true
                textView.string = text
                if let storage = textView.textStorage {
                    applyAttributes(to: storage)
                }
                textView.setSelectedRange(NSRange(location: clamped, length: 0))
                context.coordinator.isApplyingProgrammaticUpdate = false
                onCursorChange(clamped)
                onHasTextSelectionChange(false)
            } else if textView.string == text {
                if let storage = textView.textStorage {
                    applyAttributes(to: storage)
                }
            } else if textView.window?.firstResponder !== textView {
                context.coordinator.isApplyingProgrammaticUpdate = true
                textView.string = text
                if let storage = textView.textStorage {
                    applyAttributes(to: storage)
                }
                context.coordinator.isApplyingProgrammaticUpdate = false
            }
        }

        if focusTrigger != context.coordinator.lastFocusTrigger {
            context.coordinator.lastFocusTrigger = focusTrigger
            if let window = textView.window {
                window.makeFirstResponder(textView)
                let len = (textView.string as NSString).length
                if selectAllOnFocus && len > 0 {
                    textView.setSelectedRange(NSRange(location: 0, length: len))
                } else {
                    textView.setSelectedRange(NSRange(location: len, length: 0))
                }
            } else {
                textView.shouldFocusOnMoveToWindow = true
            }
        }

        updateDynamicHeight(for: textView)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    private func applyAttributes(to storage: NSTextStorage) {
        let fullRange = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        storage.setAttributes(
            [
                .font: Self.textFont,
                .foregroundColor: NSColor.labelColor
            ],
            range: fullRange
        )
        for span in highlightedSpans
        where span.range.location != NSNotFound && NSMaxRange(span.range) <= storage.length {
            storage.addAttribute(.foregroundColor, value: span.kind.nsColor, range: span.range)
        }
        storage.endEditing()
    }

    private func updateDynamicHeight(for textView: NSTextView) {
        guard textView.bounds.width > 1,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer else {
            return
        }
        layoutManager.ensureLayout(for: textContainer)
        let lineHeight = ceil(layoutManager.defaultLineHeight(for: Self.textFont))
        let maxHeight = lineHeight * CGFloat(Self.maxLines) + 2
        let usedHeight = ceil(layoutManager.usedRect(for: textContainer).height) + 2
        let targetHeight = min(max(usedHeight, lineHeight + 2), maxHeight)

        if abs(dynamicHeight - targetHeight) > 0.5 {
            DispatchQueue.main.async {
                dynamicHeight = targetHeight
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: HighlightedInputTextView
        var lastProgrammaticRevision: UInt64 = 0
        var lastFocusTrigger: UUID?
        var isApplyingProgrammaticUpdate = false

        init(_ parent: HighlightedInputTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard !isApplyingProgrammaticUpdate,
                  let textView = notification.object as? NSTextView else {
                return
            }
            let updated = textView.string
            if parent.text != updated {
                parent.text = updated
            }
            let selection = textView.selectedRange()
            parent.onCursorChange(selection.location)
            parent.onHasTextSelectionChange(selection.length > 0)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isApplyingProgrammaticUpdate,
                  let textView = notification.object as? NSTextView else {
                return
            }
            let selection = textView.selectedRange()
            parent.onCursorChange(selection.location)
            parent.onHasTextSelectionChange(selection.length > 0)
        }

        func textView(
            _ textView: NSTextView,
            shouldChangeTextIn affectedCharRange: NSRange,
            replacementString: String?
        ) -> Bool {
            guard let replacementString else { return true }
            if replacementString.rangeOfCharacter(from: .newlines) != nil {
                // Sanitize pasted multi-line text into single-line spaces
                let sanitized = replacementString
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
                if !sanitized.isEmpty {
                    textView.insertText(sanitized, replacementRange: affectedCharRange)
                }
                return false
            }
            return true
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            // Respect IME composition before intercepting navigation/submit keys
            guard !textView.hasMarkedText() else { return false }

            switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)):
                return parent.onKeyCommand(.returnKey)
            case #selector(NSResponder.cancelOperation(_:)):
                return parent.onKeyCommand(.escape)
            case #selector(NSResponder.moveDown(_:)):
                return parent.onKeyCommand(.arrowDown)
            case #selector(NSResponder.moveUp(_:)):
                return parent.onKeyCommand(.arrowUp)
            case #selector(NSResponder.insertTab(_:)):
                if parent.hasAutocompleteSuggestions {
                    return parent.onKeyCommand(.tab)
                }
                return false
            default:
                return false
            }
        }
    }
}

private final class SafeGeometryScrollView: NSScrollView {
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(NSSize(width: max(newSize.width, 0), height: max(newSize.height, 0)))
    }
}

private final class UnifiedInputNSTextView: NSTextView {
    var placeholder = "" {
        didSet { needsDisplay = true }
    }
    var shouldFocusOnMoveToWindow = false
    var onFocusChanged: ((Bool) -> Void)?

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(NSSize(width: max(newSize.width, 0), height: max(newSize.height, 0)))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if shouldFocusOnMoveToWindow, let window {
            shouldFocusOnMoveToWindow = false
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window else { return }
                window.makeFirstResponder(self)
            }
        }
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            onFocusChanged?(true)
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned {
            onFocusChanged?(false)
        }
        return resigned
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard string.isEmpty, !placeholder.isEmpty else { return }
        let origin = NSPoint(
            x: textContainerInset.width + (textContainer?.lineFragmentPadding ?? 0),
            y: textContainerInset.height
        )
        placeholder.draw(
            at: origin,
            withAttributes: [
                .font: font ?? NSFont.systemFont(ofSize: 13),
                .foregroundColor: NSColor.placeholderTextColor
            ]
        )
    }
}
