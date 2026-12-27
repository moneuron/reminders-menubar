import AppKit
import RemindersCore
import SwiftUI

/// Inline details & editing card expanded in-place when a reminder is selected.
/// Every property (title, notes, date/time, recurrence, priority, flag, urgent, tags, list,
/// external links, copy, delete) is reachable by mouse and keyboard without nested popovers.
public struct ReminderInlineEditorView: View {
    let reminder: ReminderSnapshot
    let store: any RemindersStoreProtocol
    let disambiguator: ListDisambiguator
    let isCopied: Bool
    let onCopy: () -> Void
    let onRequestDelete: () -> Void
    let onDone: () -> Void
    let onTextFocusChanged: (Bool) -> Void

    @State private var draft: ReminderDraft
    @State private var notesText: String
    @State private var newTagText = ""
    @State private var copiedLinkURL: String?

    private enum FocusField: Hashable {
        case title
        case notes
        case tag
    }
    @FocusState private var focusedField: FocusField?

    public init(
        reminder: ReminderSnapshot,
        store: any RemindersStoreProtocol,
        disambiguator: ListDisambiguator,
        isCopied: Bool,
        onCopy: @escaping () -> Void,
        onRequestDelete: @escaping () -> Void,
        onDone: @escaping () -> Void,
        onTextFocusChanged: @escaping (Bool) -> Void
    ) {
        self.reminder = reminder
        self.store = store
        self.disambiguator = disambiguator
        self.isCopied = isCopied
        self.onCopy = onCopy
        self.onRequestDelete = onRequestDelete
        self.onDone = onDone
        self.onTextFocusChanged = onTextFocusChanged
        _draft = State(initialValue: ReminderDraft(from: reminder))
        _notesText = State(initialValue: reminder.notes ?? "")
    }

    private var hasChanges: Bool {
        var normalized = draft
        let trimmedNotes = notesText.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.notes = trimmedNotes.isEmpty ? nil : notesText
        return normalized != ReminderDraft(from: reminder)
    }

    private var canSave: Bool {
        !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            titleAndNotesFields
            dateAndTimeSection
            recurrenceSection
            flagUrgentAndPrioritySection
            tagsSection
            listPickerSection

            if !reminder.externalLinks.isEmpty {
                externalLinksSection
            }

            footerActions
        }
        .onExitCommand {
            onDone()
        }
        .onChange(of: focusedField) { _, field in
            onTextFocusChanged(field != nil)
        }
        .onDisappear {
            onTextFocusChanged(false)
        }
    }

    // MARK: - Title & Notes

    private var titleAndNotesFields: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Title", text: $draft.title)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .medium))
                .focused($focusedField, equals: .title)
                .onSubmit {
                    saveAndCloseIfValid()
                }

            TextField("Notes", text: $notesText, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(2...5)
                .focused($focusedField, equals: .notes)
        }
    }

    // MARK: - Date & Time (Native macOS 26 DatePicker + Quick Presets)

    private var dateAndTimeSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                quickDateChip("Today") { applyPresetDate(daysFromToday: 0) }
                quickDateChip("Tomorrow") { applyPresetDate(daysFromToday: 1) }
                quickDateChip("Next Week") { applyPresetDate(daysFromToday: 7) }
                if draft.dueDate != nil {
                    quickDateChip("Clear") {
                        draft.dueDate = nil
                        draft.hasTime = false
                        draft.recurrence = .none
                        draft.isUrgent = false
                    }
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                if draft.dueDate != nil {
                    DatePicker(
                        "Date",
                        selection: datePickerBinding,
                        displayedComponents: [.date]
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .controlSize(.small)

                    if draft.hasTime {
                        DatePicker(
                            "Time",
                            selection: datePickerBinding,
                            displayedComponents: [.hourAndMinute]
                        )
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .controlSize(.small)

                        Button {
                            draft.hasTime = false
                            draft.isUrgent = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .help("Remove time")
                        .accessibilityLabel("Remove time")
                    } else {
                        Button("Add Time") {
                            let base = draft.dueDate ?? Date()
                            draft.dueDate = ReminderDateFormatter.nextExactHour(from: base)
                            draft.hasTime = true
                        }
                        .buttonStyle(.borderless)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    }
                } else {
                    Button {
                        draft.dueDate = Calendar.autoupdatingCurrent.startOfDay(for: Date())
                        draft.hasTime = false
                    } label: {
                        Label("Add Date", systemImage: "calendar")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                }

                Spacer(minLength: 0)
            }
        }
    }

    private var datePickerBinding: Binding<Date> {
        Binding(
            get: { draft.dueDate ?? Date() },
            set: { newDate in
                if !draft.hasTime {
                    draft.dueDate = Calendar.autoupdatingCurrent.startOfDay(for: newDate)
                } else {
                    draft.dueDate = newDate
                }
            }
        )
    }

    private func quickDateChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.06)))
    }

    private func applyPresetDate(daysFromToday: Int) {
        let cal = Calendar.autoupdatingCurrent
        let targetDay = cal.date(byAdding: .day, value: daysFromToday, to: cal.startOfDay(for: Date())) ?? Date()
        if draft.hasTime, let existing = draft.dueDate {
            let comps = cal.dateComponents([.hour, .minute], from: existing)
            draft.dueDate = cal.date(
                bySettingHour: comps.hour ?? 9,
                minute: comps.minute ?? 0,
                second: 0,
                of: targetDay
            ) ?? targetDay
        } else {
            draft.dueDate = targetDay
        }
    }

    // MARK: - Recurrence

    private var recurrenceSection: some View {
        HStack(spacing: 6) {
            Image(systemName: "repeat")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 16)

            if draft.recurrence == .custom {
                Text(reminder.recurrenceDescription ?? "Custom")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)

                Button {
                    draft.recurrence = .none
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Clear custom recurrence")
                .accessibilityLabel("Clear custom recurrence")
            } else {
                Picker("Repeat", selection: $draft.recurrence) {
                    ForEach(ReminderRecurrence.standardCases, id: \.self) { option in
                        Text(option.displayTitle).tag(option)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .disabled(draft.dueDate == nil)
                .opacity(draft.dueDate == nil ? 0.5 : 1.0)
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - Flag, Urgent & Priority

    private var flagUrgentAndPrioritySection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                togglePill(
                    title: "Flag",
                    symbol: draft.isFlagged ? "flag.fill" : "flag",
                    isActive: draft.isFlagged,
                    activeColor: UITheme.flagOrange
                ) {
                    draft.isFlagged.toggle()
                }

                togglePill(
                    title: "Urgent",
                    symbol: "alarm",
                    isActive: draft.isUrgent,
                    activeColor: UITheme.urgentPurple
                ) {
                    draft.isUrgent.toggle()
                    if draft.isUrgent && (!draft.hasTime || draft.dueDate == nil) {
                        draft.dueDate = ReminderDateFormatter.nextExactHour(from: draft.dueDate ?? Date())
                        draft.hasTime = true
                    }
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.3")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)

                ForEach([ReminderPriority.none, .low, .medium, .high], id: \.self) { priority in
                    let isSelected = draft.priority == priority
                    Button {
                        draft.priority = priority
                    } label: {
                        Text(priority.displayTitle)
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func togglePill(
        title: String,
        symbol: String,
        isActive: Bool,
        activeColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                Text(title)
            }
            .font(.system(size: 11, weight: isActive ? .semibold : .regular))
            .foregroundStyle(isActive ? activeColor : Color.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isActive ? activeColor.opacity(0.15) : Color.primary.opacity(0.06))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tags

    private var tagsSection: some View {
        let unusedSuggestions = store.availableTags.filter { !draft.tags.contains($0) }

        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: "number")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(draft.tags) { tag in
                            HStack(spacing: 2) {
                                Text(tag.name)
                                Button {
                                    draft.tags.removeAll { $0.id == tag.id }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 7.5, weight: .bold))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove tag \(tag.name)")
                            }
                            .font(.system(size: 10.5))
                            .foregroundStyle(UITheme.tagPurple)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 5).fill(UITheme.tagPurple.opacity(0.12)))
                        }

                        TextField("Add tag…", text: $newTagText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11))
                            .frame(minWidth: 64)
                            .focused($focusedField, equals: .tag)
                            .onSubmit { commitNewTag() }
                            .onChange(of: newTagText) { _, val in
                                if val.last == "," || val.last == " " {
                                    commitNewTag()
                                }
                            }
                    }
                }
            }

            if !unusedSuggestions.isEmpty && focusedField == .tag {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(unusedSuggestions.prefix(6)) { tag in
                            Button("+\(tag.name)") {
                                if !draft.tags.contains(tag) {
                                    draft.tags.append(tag)
                                }
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.06)))
                        }
                    }
                    .padding(.leading, 22)
                }
            }
        }
    }

    private func commitNewTag() {
        let cleaned = newTagText
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "#,")))
        newTagText = ""
        guard !cleaned.isEmpty else { return }
        let tag = ReminderTag(cleaned)
        if !draft.tags.contains(tag) {
            draft.tags.append(tag)
        }
    }

    // MARK: - List Picker

    private var listPickerSection: some View {
        let writableLists = store.lists.filter(\.allowsContentModifications)
        let hasSubtasks = !reminder.subtasks.isEmpty

        return HStack(spacing: 6) {
            Image(systemName: "folder")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 16)

            if hasSubtasks {
                if let current = store.list(for: draft.calendarId) {
                    Text("\(disambiguator.displayTitle(for: current)) (has subtasks)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            } else {
                Picker("List", selection: $draft.calendarId) {
                    ForEach(writableLists) { list in
                        Text(disambiguator.displayTitle(for: list)).tag(list.id)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - External Links

    private var externalLinksSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(reminder.externalLinks) { link in
                HStack(spacing: 5) {
                    Link(destination: link.url) {
                        HStack(spacing: 4) {
                            Image(systemName: link.source == .mail ? "envelope" : (link.source == .attached ? "safari" : "link"))
                                .font(.system(size: 10))
                            Text(link.source == .mail ? "Mail" : link.url.absoluteString)
                                .font(.system(size: 10.5))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 2)

                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(link.url.absoluteString, forType: .string)
                        copiedLinkURL = link.url.absoluteString
                        Task {
                            try? await Task.sleep(for: .seconds(1.2))
                            if copiedLinkURL == link.url.absoluteString {
                                copiedLinkURL = nil
                            }
                        }
                    } label: {
                        Image(systemName: copiedLinkURL == link.url.absoluteString ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10))
                            .foregroundStyle(copiedLinkURL == link.url.absoluteString ? UITheme.successGreen : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Copy link URL")
                    .accessibilityLabel("Copy link URL")
                }
            }
        }
    }

    // MARK: - Footer Actions

    private var footerActions: some View {
        HStack(spacing: 8) {
            Button(role: .destructive, action: onRequestDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 11.5))
                    .foregroundStyle(UITheme.destructiveRed)
            }
            .buttonStyle(.borderless)
            .help("Delete reminder (⌘⌫)")
            .accessibilityLabel("Delete reminder")

            Button(action: onCopy) {
                HStack(spacing: 3) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    if isCopied {
                        Text("Copied")
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(isCopied ? UITheme.successGreen : .secondary)
            }
            .buttonStyle(.borderless)
            .help("Copy reminder (⌘C)")
            .accessibilityLabel("Copy reminder")

            Spacer()

            Button("Cancel", action: onDone)
                .buttonStyle(.borderless)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

            Button("Save") {
                saveAndCloseIfValid()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(!canSave || !hasChanges)
            .keyboardShortcut(.return, modifiers: .command)
        }
        .padding(.top, 2)
    }

    private func saveAndCloseIfValid() {
        commitNewTag()
        let trimmedTitle = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        var toSave = draft
        toSave.title = trimmedTitle
        let trimmedNotes = notesText.trimmingCharacters(in: .whitespacesAndNewlines)
        toSave.notes = trimmedNotes.isEmpty ? nil : notesText

        if toSave != ReminderDraft(from: reminder) {
            Task {
                await store.updateReminder(id: reminder.id, draft: toSave)
            }
        }
        onDone()
    }
}
