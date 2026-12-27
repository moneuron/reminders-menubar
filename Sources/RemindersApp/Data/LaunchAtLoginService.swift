import Foundation
import Observation
import RemindersCore
import ServiceManagement

/// macOS 26+ Launch at Login controller using `SMAppService.mainApp` exclusively.
/// Surfaces registration errors cleanly instead of swallowing them and keeps `isEnabled`
/// true ONLY when macOS actually reports `.enabled`.
@MainActor
@Observable
public final class LaunchAtLoginService: LaunchAtLoginControlling {
    public private(set) var status: LaunchAtLoginStatus = .disabled
    public private(set) var lastErrorMessage: String?

    public var isEnabled: Bool {
        status == .enabled
    }

    public init() {
        refresh()
    }

    public func refresh() {
        status = mapStatus(SMAppService.mainApp.status)
        if status == .enabled {
            lastErrorMessage = nil
        }
    }

    public func setEnabled(_ enabled: Bool) {
        lastErrorMessage = nil
        let service = SMAppService.mainApp

        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch let nsError as NSError {
            let isAlreadyRegistered = enabled && nsError.code == kSMErrorAlreadyRegistered
            let isAlreadyUnregistered = !enabled && nsError.code == kSMErrorJobNotFound
            if !isAlreadyRegistered && !isAlreadyUnregistered {
                lastErrorMessage = friendlyErrorMessage(for: nsError, enabling: enabled)
            }
        }

        refresh()
    }

    public func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private func mapStatus(_ raw: SMAppService.Status) -> LaunchAtLoginStatus {
        switch raw {
        case .enabled:
            return .enabled
        case .notRegistered:
            return .disabled
        case .requiresApproval:
            return .requiresApproval
        case .notFound:
            return .unavailable
        @unknown default:
            return .unavailable
        }
    }

    private func friendlyErrorMessage(for error: NSError, enabling: Bool) -> String {
        switch error.code {
        case kSMErrorLaunchDeniedByUser:
            return "Launch at Login requires approval in System Settings → Login Items."
        case kSMErrorInvalidSignature:
            return "macOS requires a signed app in Applications or manual approval in Login Items."
        default:
            let action = enabling ? "enable" : "disable"
            return "Could not \(action) Launch at Login: \(error.localizedDescription)"
        }
    }
}
