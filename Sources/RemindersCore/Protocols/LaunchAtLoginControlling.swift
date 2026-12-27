import Foundation

@MainActor
public protocol LaunchAtLoginControlling: AnyObject {
    var status: LaunchAtLoginStatus { get }
    var isEnabled: Bool { get }
    var lastErrorMessage: String? { get }
    func refresh()
    func setEnabled(_ enabled: Bool)
    func openSystemSettings()
}
