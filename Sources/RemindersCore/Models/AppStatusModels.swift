import Foundation

public enum RemindersAuthorizationStatus: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

public enum LaunchAtLoginStatus: Equatable, Sendable {
    case enabled
    case disabled
    case requiresApproval
    case unavailable
}

public enum AppError: Error, Equatable, LocalizedError, Sendable {
    case notAuthorized
    case listNotFound(id: String)
    case reminderNotFound(id: String)
    case saveFailed(String)
    case deleteFailed(String)
    case privateAPIFailed(operation: String, message: String)
    case launchAtLoginFailed(String)

    public var errorDescription: String? {
        switch self {
        case .notAuthorized:
            return "Reminders access is not granted."
        case .listNotFound(let id):
            return "Reminder list not found (\(id))."
        case .reminderNotFound(let id):
            return "Reminder not found (\(id))."
        case .saveFailed(let message):
            return "Failed to save reminder: \(message)"
        case .deleteFailed(let message):
            return "Failed to delete reminder: \(message)"
        case .privateAPIFailed(let operation, let message):
            return "Failed to update \(operation): \(message)"
        case .launchAtLoginFailed(let message):
            return "Failed to update Launch at Login: \(message)"
        }
    }
}

public struct MenuBarPresentation: Equatable, Sendable {
    public let count: Int
    public let previewText: String?
    public let icon: RmbIcon
    public let hideIconWhenContentIsShown: Bool
    public let hideCounterWhenPreviewIsShown: Bool

    public init(
        count: Int = 0,
        previewText: String? = nil,
        icon: RmbIcon = .defaultIcon,
        hideIconWhenContentIsShown: Bool = false,
        hideCounterWhenPreviewIsShown: Bool = false
    ) {
        self.count = count
        self.previewText = previewText
        self.icon = icon
        self.hideIconWhenContentIsShown = hideIconWhenContentIsShown
        self.hideCounterWhenPreviewIsShown = hideCounterWhenPreviewIsShown
    }

    public var isContentVisible: Bool {
        count > 0 || previewText != nil
    }

    public var shouldShowIcon: Bool {
        !(hideIconWhenContentIsShown && isContentVisible)
    }

    public var buttonTitle: String {
        if let previewText {
            if !hideCounterWhenPreviewIsShown && count > 0 {
                return "\(count) · \(previewText)"
            }
            return previewText
        }
        return count > 0 ? String(count) : ""
    }
}
