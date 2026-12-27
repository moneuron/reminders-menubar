import SwiftUI

struct GeneralSettingsTab: View {
    @ObservedObject var userPreferences = UserPreferences.shared
    @ObservedObject private var launchAtLoginService = LaunchAtLoginService.shared

    var body: some View {
        Form {
            SettingsSection {
                Toggle(
                    "Launch at login",
                    isOn: Binding(
                        get: { launchAtLoginService.isEnabled },
                        set: { launchAtLoginService.setEnabled($0) }
                    )
                )
                .disabled(launchAtLoginService.status == .unavailable)

                launchAtLoginStatusNote
            }

            SettingsDivider()

            SettingsSection("Color scheme:") {
                Picker(String(""), selection: $userPreferences.rmbColorScheme) {
                    Text(RmbColorScheme.system.title).tag(RmbColorScheme.system)
                    Divider()
                    Text(RmbColorScheme.light.title).tag(RmbColorScheme.light)
                    Text(RmbColorScheme.dark.title).tag(RmbColorScheme.dark)
                }
                .pickerStyle(.menu)
                .labelsHidden()

                Toggle(
                    "Reduce transparency",
                    isOn: Binding(
                        get: { !userPreferences.preferTransparentBackground || userPreferences.reduceTransparency },
                        set: { userPreferences.preferTransparentBackground = !$0 }
                    )
                )
                .disabled(userPreferences.reduceTransparency)
            }

            SettingsDivider()

            SettingsSection {
                Button("Reload data") {
                    NotificationCenter.default.post(name: .remindersDataShouldUpdate, object: nil)
                }
            }
        }
        .padding(20)
        .onAppear {
            launchAtLoginService.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLoginService.refresh()
        }
    }

    @ViewBuilder private var launchAtLoginStatusNote: some View {
        switch launchAtLoginService.status {
        case .requiresApproval:
            Text("Approval is required in System Settings before the app can launch at login.")
                .modifier(SettingsNoteStyle())

            Button("Open login items settings") {
                launchAtLoginService.openSystemSettings()
            }
        case .unavailable:
            Text("The app's login item couldn’t be found. This usually means the app wasn’t installed correctly or is not in the Applications folder.")
                .modifier(SettingsNoteStyle())
        case .enabled, .disabled:
            EmptyView()
        }
    }
}

#Preview {
    GeneralSettingsTab()
}
