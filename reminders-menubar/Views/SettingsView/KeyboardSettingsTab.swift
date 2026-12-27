import SwiftUI

struct KeyboardSettingsTab: View {
    private var dateShortcutExample: String {
        let exampleDate = Calendar.current.date(
            bySettingHour: 15,
            minute: 0,
            second: 0,
            of: Date()
        ) ?? Date()
        return exampleDate
            .relativeDateDescription(withTime: true)
            .replacingOccurrences(of: ", ", with: " ")
            .lowercased(with: Locale.autoupdatingCurrent)
    }

    var body: some View {
        Form {
            SettingsSection("Smart input:") {
                Text("Add reminder details using these patterns")

                TypingShortcutRow(
                    shortcuts: [dateShortcutExample],
                    description: "Set a due date or time",
                    highlightColor: .rmbColor(.dateHighlight)
                )
                TypingShortcutRow(
                    shortcuts: ["@work", "/personal"],
                    description: "Choose a reminder list by name"
                )
                TypingShortcutRow(
                    shortcuts: ["!", "!!", "!!!"],
                    description: "Set low, medium, or high priority",
                    highlightColor: .rmbColor(.priorityHighlight)
                )
                TypingShortcutRow(
                    shortcuts: ["!f"],
                    description: "Flag the reminder",
                    highlightColor: .rmbColor(.flaggedHighlight)
                )
                TypingShortcutRow(
                    shortcuts: ["!u"],
                    description: "Mark the reminder as urgent",
                    highlightColor: .rmbColor(.urgentHighlight)
                )
                TypingShortcutRow(
                    shortcuts: ["#tag"],
                    description: "Add a tag",
                    highlightColor: .rmbColor(.tagHighlight)
                )
            }
        }
        .padding(20)
    }
}

private struct TypingShortcutRow: View {
    let shortcuts: [String]
    let description: String
    var highlightColor: Color = .primary

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            HStack(spacing: 4) {
                ForEach(shortcuts, id: \.self) { shortcut in
                    Text(shortcut)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundColor(highlightColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(highlightColor.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(width: 128, alignment: .leading)

            Text(description)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    KeyboardSettingsTab()
}
