import AppKit
import RemindersCore
import SwiftUI

public enum UnifiedInputKeyCommand: Equatable, Sendable {
    case returnKey
    case escape
    case arrowDown
    case arrowUp
    case tab
    case space
}

/// Slim, borderless top unified input bar matching the quiet minimal aesthetic:
/// `+` on the shared 14 pt left edge, `"New or search"` input, trailing `"..."` inside the row,
/// and ONE quiet secondary-text line while typing (no boxed buttons, no multi-pill chip bar).
public struct UnifiedInputFieldView<TrailingAccessory: View>: View {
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
    let trailingAccessory: TrailingAccessory

    @State private var dynamicHeight: CGFloat = 18

    public init(
        text: Binding<String>,
        highlightedSpans: [UIHighlightSpan],
        parsedDraft: UIParsedDraft,
        lists: [ListDescriptor],
        defaultListId: String?,
        hasSelectedMatch: Bool,
        isTransparent: Bool,
        programmaticRevision: UInt64,
        programmaticCursorUTF16: Int?,
        focusTrigger: UUID,
        selectAllOnFocus: Bool,
        autocompleteSuggestions: [UIAutocompleteSuggestion],
        selectedAutocompleteIndex: Int?,
        onCursorChange: @escaping (Int) -> Void,
        onKeyCommand: @escaping (UnifiedInputKeyCommand) -> Bool,
        onSelectAutocomplete: @escaping (Int) -> Void,
        onClearText: @escaping () -> Void,
        onHasTextSelectionChange: @escaping (Bool) -> Void,
        onFocusChange: @escaping (Bool) -> Void,
        @ViewBuilder trailingAccessory: () -> TrailingAccessory
    ) {
        _text = text
        self.highlightedSpans = highlightedSpans
        self.parsedDraft = parsedDraft
        self.lists = lists
        self.defaultListId = defaultListId
        self.hasSelectedMatch = hasSelectedMatch
        self.isTransparent = isTransparent
        self.programmaticRevision = programmaticRevision
        self.programmaticCursorUTF16 = programmaticCursorUTF16
        self.focusTrigger = focusTrigger
        self.selectAllOnFocus = selectAllOnFocus
        self.autocompleteSuggestions = autocompleteSuggestions
        self.selectedAutocompleteIndex = selectedAutocompleteIndex
        self.onCursorChange = onCursorChange
        self.onKeyCommand = onKeyCommand
        self.onSelectAutocomplete = onSelectAutocomplete
        self.onClearText = onClearText
        self.onHasTextSelectionChange = onHasTextSelectionChange
        self.onFocusChange = onFocusChange
        self.trailingAccessory = trailingAccessory()
    }

    public var body: some View {
        let isTyping = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        VStack(alignment: .leading, spacing: 0) {
            // Single slim top row: `+` + borderless "New or search" + borderless "..."
            HStack(alignment: .top, spacing: UITheme.columnSpacing) {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(.secondary)
                    .frame(width: UITheme.leadingColumnWidth, height: 18)
                    .accessibilityHidden(true)

                HighlightedInputTextView(
                    text: $text,
                    placeholder: "New or search",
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

                HStack(spacing: 6) {
                    if !text.isEmpty {
                        Button(action: onClearText) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                                .frame(width: 16, height: 18)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Clear input (Esc)")
                        .accessibilityLabel("Clear input")
                    }

                    trailingAccessory
                }
            }
            .padding(.horizontal, UITheme.horizontalInset)
            .padding(.top, 11)
            .padding(.bottom, isTyping && autocompleteSuggestions.isEmpty ? 4 : 9)

            // Autocomplete dropdown OR one quiet parsed-metadata summary line while typing
            if !autocompleteSuggestions.isEmpty {
                AutocompleteDropdownView(
                    suggestions: autocompleteSuggestions,
                    selectedIndex: selectedAutocompleteIndex,
                    isTransparent: isTransparent,
                    onSelect: onSelectAutocomplete
                )
                .padding(.horizontal, UITheme.horizontalInset)
                .padding(.bottom, 8)
            } else if isTyping, let summary = quietParsedSummaryLine {
                Text(summary)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.leading, UITheme.textColumnLeading)
                    .padding(.trailing, UITheme.horizontalInset)
                    .padding(.bottom, 8)
            }

            // Single subtle hairline separator beneath the input row
            Rectangle()
                .fill(UITheme.hairlineSeparator())
                .frame(height: 0.5)
                .padding(.horizontal, UITheme.horizontalInset)
        }
    }

    /// One quiet secondary-text line showing parsed date, target list, and any extra parsed attributes.
    private var quietParsedSummaryLine: String? {
        var parts: [String] = []

        if let dueDate = parsedDraft.dueDate {
            parts.append(ReminderDateFormatter.relativeDescription(for: dueDate, hasTime: parsedDraft.hasTime))
        }

        if let targetList = resolvedTargetList {
            let disambiguator = ListDisambiguator(lists: lists)
            parts.append(disambiguator.displayTitle(for: targetList))
        }

        if parsedDraft.recurrence != .none {
            parts.append(parsedDraft.recurrence.displayTitle)
        }

        if parsedDraft.priority != .none {
            parts.append("\(parsedDraft.priority.displayTitle) priority")
        }

        if parsedDraft.isFlagged {
            parts.append("Flagged")
        }

        if parsedDraft.isUrgent {
            parts.append("Urgent")
        }

        if !parsedDraft.tags.isEmpty {
            parts.append(parsedDraft.tags.map { "#\($0.name)" }.joined(separator: " "))
        }

        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " · ")
    }

    private var resolvedTargetList: ListDescriptor? {
        if let explicitId = parsedDraft.listId {
            return lists.first(where: { $0.id == explicitId })
        }
        if parsedDraft.canCreate, let fallbackId = defaultListId {
            return lists.first(where: { $0.id == fallbackId })
        }
        return nil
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
                    .padding(.vertical, 4.5)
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

// MARK: - AppKit Highlighted Text View (Focused Programmatic Clear, IME Safety & Space-to-Complete)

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
        let scrollView = SafeGeometryScrollView(frame: NSRect(x: 0, y: 0, width: 200, height: 18))
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = UnifiedInputNSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 18))
        textView.minSize = NSSize(width: 0, height: 18)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: 200, height: CGFloat.greatestFiniteMagnitude)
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
        textView.textContainer?.lineFragmentPadding = 0
        textView.delegate = context.coordinator
        textView.onFocusChanged = { isFocused in
            context.coordinator.parent.onFocusChange(isFocused)
        }
        textView.onSpaceKey = {
            context.coordinator.parent.onKeyCommand(.space)
        }
        textView.onLayoutWidthChanged = { [weak coordinator = context.coordinator, weak textView] in
            guard let coordinator, let textView else { return }
            coordinator.parent.updateDynamicHeight(for: textView)
        }

        scrollView.documentView = textView
        scrollView.onContentWidthChanged = { [weak coordinator = context.coordinator, weak textView] newWidth in
            guard let coordinator, let textView, newWidth > 1 else { return }
            if abs(textView.frame.width - newWidth) > 0.5 {
                textView.setFrameSize(NSSize(width: newWidth, height: textView.frame.height))
            }
            coordinator.parent.updateDynamicHeight(for: textView)
        }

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
        let effectiveWidth = textView.enclosingScrollView?.contentSize.width ?? textView.bounds.width
        guard effectiveWidth > 1,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer else {
            return
        }
        if abs(textContainer.containerSize.width - effectiveWidth) > 0.5 {
            textContainer.containerSize = NSSize(width: effectiveWidth, height: CGFloat.greatestFiniteMagnitude)
        }
        layoutManager.ensureLayout(for: textContainer)
        let lineHeight = ceil(layoutManager.defaultLineHeight(for: Self.textFont))
        let insetY = textView.textContainerInset.height * 2
        let maxHeight = lineHeight * CGFloat(Self.maxLines) + insetY
        let usedHeight = ceil(layoutManager.usedRect(for: textContainer).height) + insetY
        let targetHeight = min(max(usedHeight, lineHeight + insetY), maxHeight)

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
            parent.updateDynamicHeight(for: textView)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isApplyingProgrammaticUpdate,
                  let textView = notification.object as? NSTextView else {
                return
            }
            let selection = textView.selectedRange()
            parent.onCursorChange(selection.location)
            parent.onHasTextSelectionChange(selection.length > 0)
            parent.updateDynamicHeight(for: textView)
        }

        func textView(
            _ textView: NSTextView,
            shouldChangeTextIn affectedCharRange: NSRange,
            replacementString: String?
        ) -> Bool {
            guard let replacementString else { return true }
            if replacementString.rangeOfCharacter(from: .newlines) != nil {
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
    var onContentWidthChanged: ((CGFloat) -> Void)?
    private var lastReportedWidth: CGFloat = 0

    override func setFrameSize(_ newSize: NSSize) {
        let clamped = NSSize(width: max(newSize.width, 0), height: max(newSize.height, 0))
        super.setFrameSize(clamped)
        notifyWidthIfNeeded()
    }

    override func layout() {
        super.layout()
        notifyWidthIfNeeded()
    }

    private func notifyWidthIfNeeded() {
        let width = contentSize.width
        guard width > 1, abs(width - lastReportedWidth) > 0.5 else { return }
        lastReportedWidth = width
        onContentWidthChanged?(width)
    }
}

private final class UnifiedInputNSTextView: NSTextView {
    var placeholder = "" {
        didSet { needsDisplay = true }
    }
    var shouldFocusOnMoveToWindow = false
    var onFocusChanged: ((Bool) -> Void)?
    var onSpaceKey: (() -> Bool)?
    var onLayoutWidthChanged: (() -> Void)?
    private var lastLayoutWidth: CGFloat = 0

    override func setFrameSize(_ newSize: NSSize) {
        let clamped = NSSize(width: max(newSize.width, 0), height: max(newSize.height, 0))
        super.setFrameSize(clamped)
        if clamped.width > 1, abs(clamped.width - lastLayoutWidth) > 0.5 {
            lastLayoutWidth = clamped.width
            onLayoutWidthChanged?()
        }
    }

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if !hasMarkedText(),
           modifiers.isEmpty,
           event.charactersIgnoringModifiers == " ",
           onSpaceKey?() == true {
            return
        }
        super.keyDown(with: event)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onLayoutWidthChanged?()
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
