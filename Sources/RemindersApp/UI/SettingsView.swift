import AppKit
import RemindersCore
import SwiftUI

/// Compact, single-card Settings window with no tabs.
/// Matches the quiet minimal aesthetic: Launch at login, Menu bar shows, New reminders go to, and version footer.
public struct SettingsView: View {
    public let store: any RemindersStoreProtocol
    public let preferences: any PreferencesStoreProtocol
    public let launchAtLogin: any LaunchAtLoginControlling

    public init(
        store: any RemindersStoreProtocol,
        preferences: any PreferencesStoreProtocol,
        launchAtLogin: any LaunchAtLoginControlling
    ) {
        self.store = store
        self.preferences = preferences
        self.launchAtLogin = launchAtLogin
    }

    private var versionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        return "Version \(short)"
    }

    private var launchAtLoginHelpMessage: String? {
        if let errorMessage = launchAtLogin.lastErrorMessage {
            return errorMessage
        }
        switch launchAtLogin.status {
        case .requiresApproval:
            return "Launch at login needs approval in System Settings → General → Login Items."
        case .unavailable:
            return "Move Reminders MenuBar to Applications or add it in Login Items."
        case .enabled, .disabled:
            return nil
        }
    }

    public var body: some View {
        let writableLists = store.lists.filter(\.allowsContentModifications)
        let disambiguator = ListDisambiguator(lists: writableLists)
        let selectedDefaultList = writableLists.first(where: { $0.id == store.defaultListId })
            ?? writableLists.first(where: \.isDefault)
            ?? writableLists.first

        VStack(alignment: .leading, spacing: 14) {
            Text("Settings")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)

            VStack(alignment: .leading, spacing: 12) {
                launchAtLoginRow
                menuBarShowsRow
                defaultListRow(
                    writableLists: writableLists,
                    selectedList: selectedDefaultList,
                    disambiguator: disambiguator
                )
            }

            Text(versionText)
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(width: 320, alignment: .leading)
        .onAppear {
            launchAtLogin.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin.refresh()
        }
    }

    private var launchAtLoginRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Text("Launch at login")
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)

                Spacer()

                Toggle(
                    "Launch at login",
                    isOn: Binding(
                        get: { launchAtLogin.isEnabled },
                        set: { launchAtLogin.setEnabled($0) }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(launchAtLogin.status == .unavailable)
            }

            if let helpMessage = launchAtLoginHelpMessage {
                VStack(alignment: .leading, spacing: 4) {
                    Text(helpMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button("Open Login Items Settings…") {
                        launchAtLogin.openSystemSettings()
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 11.5))
                }
                .padding(.top, 2)
            }
        }
    }

    private var menuBarShowsRow: some View {
        HStack(spacing: 12) {
            Text("Menu bar shows")
                .font(.system(size: 13))
                .foregroundStyle(.primary)

            Spacer()

            Menu {
                ForEach(MenuBarDisplayMode.allCases) { mode in
                    Button {
                        preferences.menuBarDisplayMode = mode
                    } label: {
                        if preferences.menuBarDisplayMode == mode {
                            Label(mode.title, systemImage: "checkmark")
                        } else {
                            Text(mode.title)
                        }
                    }
                }
            } label: {
                Text(preferences.menuBarDisplayMode.title)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Menu bar shows")
            .accessibilityValue(preferences.menuBarDisplayMode.title)
        }
    }

    private func defaultListRow(
        writableLists: [ListDescriptor],
        selectedList: ListDescriptor?,
        disambiguator: ListDisambiguator
    ) -> some View {
        let selectedTitle = selectedList.map { disambiguator.displayTitle(for: $0) } ?? "Reminders"

        return HStack(spacing: 12) {
            Text("New reminders go to")
                .font(.system(size: 13))
                .foregroundStyle(.primary)

            Spacer()

            if writableLists.isEmpty {
                Text(selectedTitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.tertiary)
            } else {
                Menu {
                    ForEach(writableLists) { list in
                        Button {
                            store.setDefaultListId(list.id)
                        } label: {
                            let title = disambiguator.displayTitle(for: list)
                            if list.id == selectedList?.id {
                                Label(title, systemImage: "checkmark")
                            } else {
                                Text(title)
                            }
                        }
                    }
                } label: {
                    Text(selectedTitle)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel("New reminders go to")
                .accessibilityValue(selectedTitle)
            }
        }
    }
}
