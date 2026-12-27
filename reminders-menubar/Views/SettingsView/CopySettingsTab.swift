import SwiftUI

struct CopySettingsTab: View {
    @ObservedObject var userPreferences = UserPreferences.shared

    var body: some View {
        Form {
            SettingsSection("Properties:") {
                VStack(spacing: 0) {
                    let visibleOptions = userPreferences.copyPropertyOptions.enumerated()
                    ForEach(Array(visibleOptions), id: \.element.id) { index, option in
                        if index > 0 {
                            Divider()
                        }
                        CopyPropertyRow(
                            option: option,
                            isFirst: index == 0,
                            isLast: index == userPreferences.copyPropertyOptions.count - 1,
                            onToggle: {
                                userPreferences.copyPropertyOptions[index].isEnabled.toggle()
                            },
                            onMoveUp: {
                                moveOption(from: index, direction: -1)
                            },
                            onMoveDown: {
                                moveOption(from: index, direction: 1)
                            }
                        )
                    }
                }
                .frame(maxWidth: 250)
                .background(Color.secondary.opacity(0.08))
                .cornerRadius(8)

                Text("Select and reorder the properties to include when copying a reminder")
                    .modifier(SettingsNoteStyle())
                    .padding(.bottom, 6)

                Toggle("Include property names", isOn: $userPreferences.copyIncludePropertyNames)
            }

            SettingsDivider()

            SettingsSection("Preview:") {
                if hasEnabledOptions {
                    Text(previewText)
                        .font(.system(.body, design: .monospaced))
                        .padding(10)
                        .fixedSize(horizontal: false, vertical: true)
                        .background(Color.secondary.opacity(0.08))
                        .cornerRadius(8)
                } else {
                    Text("Select at least one property to enable copying")
                        .modifier(SettingsNoteStyle())
                }
            }
        }
        .padding(20)
    }

    private func moveOption(from index: Int, direction: Int) {
        let newIndex = index + direction
        guard newIndex >= 0 && newIndex < userPreferences.copyPropertyOptions.count else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            userPreferences.copyPropertyOptions.swapAt(index, newIndex)
        }
    }

    private var hasEnabledOptions: Bool {
        userPreferences.copyPropertyOptions.contains(where: \.isEnabled)
    }

    private var previewText: String {
        ReminderCopyService.previewText(
            options: userPreferences.copyPropertyOptions,
            includePropertyNames: userPreferences.copyIncludePropertyNames
        )
    }
}

private struct CopyPropertyRow: View {
    let option: CopyPropertyOption
    let isFirst: Bool
    let isLast: Bool
    let onToggle: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void

    var body: some View {
        HStack {
            Button(action: onToggle) {
                Image(rmbSymbol: option.isEnabled ? .checkmarkCircleFill : .circle)
                    .foregroundColor(option.isEnabled ? .accentColor : .secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(option.property.displayName)
            .accessibilityValue(option.isEnabled ? "Enabled" : "Disabled")

            Text(option.property.displayName)
                .foregroundColor(option.isEnabled ? .primary : .secondary)

            Spacer()

            HStack(spacing: 2) {
                Button(action: onMoveUp) {
                    Image(rmbSymbol: .chevronUp)
                        .font(.caption)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isFirst)
                .opacity(isFirst ? 0.3 : 1)
                .accessibilityLabel(
                    "Move \(option.property.displayName) up"
                )

                Button(action: onMoveDown) {
                    Image(rmbSymbol: .chevronDown)
                        .font(.caption)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isLast)
                .opacity(isLast ? 0.3 : 1)
                .accessibilityLabel(
                    "Move \(option.property.displayName) down"
                )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 2)
    }
}

#Preview {
    CopySettingsTab()
}
