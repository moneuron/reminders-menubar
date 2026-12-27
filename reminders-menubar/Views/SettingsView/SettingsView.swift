import SwiftUI

enum SettingsTab: Hashable {
    case general
    case menuBar
    case sections
    case reminders
    case copy
    case keyboard
    case about
}

struct SettingsView: View {
    @ObservedObject private var coordinator = SettingsCoordinator.shared

    var body: some View {
        TabView(selection: $coordinator.selectedTab) {
            GeneralSettingsTab()
                .tabItem {
                    Label("General", rmbSymbol: .gearshape)
                }
                .tag(SettingsTab.general)

            MenuBarSettingsTab()
                .tabItem {
                    Label("Menu bar", rmbSymbol: .menubarRectangle)
                }
                .tag(SettingsTab.menuBar)

            SectionsSettingsTab()
                .tabItem {
                    Label("Sections", rmbSymbol: .textBelowFolder)
                }
                .tag(SettingsTab.sections)

            ReminderSettingsTab()
                .tabItem {
                    Label("Reminders", rmbSymbol: .listBullet)
                }
                .tag(SettingsTab.reminders)

            CopySettingsTab()
                .tabItem {
                    Label("Copy", rmbSymbol: .docOnDoc)
                }
                .tag(SettingsTab.copy)

            KeyboardSettingsTab()
                .tabItem {
                    Label("Keyboard", rmbSymbol: .keyboard)
                }
                .tag(SettingsTab.keyboard)

            AboutSettingsTab()
                .tabItem {
                    Label("About", rmbSymbol: .infoCircle)
                }
                .tag(SettingsTab.about)
        }
        .frame(width: 620)
    }
}

#Preview {
    SettingsView()
}
