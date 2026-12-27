import Cocoa

extension Notification.Name {
    static let openSettingsRequest = Notification.Name("openSettingsRequest")
    static let remindersDataShouldUpdate = Notification.Name("remindersDataShouldUpdate")
}

extension NSApplication {
    @MainActor
    func openAppSettings(tab: SettingsTab = .general) {
        SettingsCoordinator.shared.selectedTab = tab
        AppDelegate.shared.popover.performClose(nil)
        SettingsOpenerBridge.shared.requestOpen()
    }
}
