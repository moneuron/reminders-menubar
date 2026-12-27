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

public struct ReminderCompletionState: Equatable, Sendable {
    public let reminderId: String
    public let wasCompleted: Bool

    public init(reminderId: String, wasCompleted: Bool) {
        self.reminderId = reminderId
        self.wasCompleted = wasCompleted
    }
}

public struct CompletionUndoRecord: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let reminderId: String
    public let title: String
    public let didComplete: Bool
    public let previousStates: [ReminderCompletionState]

    public init(
        id: UUID = UUID(),
        reminderId: String,
        title: String,
        didComplete: Bool,
        previousStates: [ReminderCompletionState]
    ) {
        self.id = id
        self.reminderId = reminderId
        self.title = title
        self.didComplete = didComplete
        self.previousStates = previousStates
    }
}

public struct MenuBarPresentation: Equatable, Sendable {
    public let displayMode: MenuBarDisplayMode
    public let count: Int
    public let previewText: String?

    public init(
        displayMode: MenuBarDisplayMode = .iconAndCount,
        count: Int = 0,
        previewText: String? = nil
    ) {
        self.displayMode = displayMode
        self.count = count
        self.previewText = previewText
    }

    public var buttonTitle: String {
        switch displayMode {
        case .iconOnly:
            return ""
        case .iconAndCount:
            return count > 0 ? String(count) : ""
        case .nextReminder:
            return previewText ?? ""
        }
    }
}
