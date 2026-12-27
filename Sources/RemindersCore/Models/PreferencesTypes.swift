import Foundation

public enum MenuBarDisplayMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case iconOnly
    case iconAndCount
    case nextReminder

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .iconOnly: "Icon"
        case .iconAndCount: "Icon + count"
        case .nextReminder: "Next reminder"
        }
    }
}
