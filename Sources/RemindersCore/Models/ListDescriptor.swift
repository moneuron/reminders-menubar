import Foundation

public struct ListDescriptor: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let title: String
    public let sourceTitle: String?
    public let color: RGBAColor
    public let isDefault: Bool
    public let allowsContentModifications: Bool

    public init(
        id: String,
        title: String,
        sourceTitle: String? = nil,
        color: RGBAColor = .defaultBlue,
        isDefault: Bool = false,
        allowsContentModifications: Bool = true
    ) {
        self.id = id
        self.title = title
        self.sourceTitle = sourceTitle
        self.color = color
        self.isDefault = isDefault
        self.allowsContentModifications = allowsContentModifications
    }

    public func displayTitle(includingSource: Bool) -> String {
        guard includingSource, let sourceTitle, !sourceTitle.isEmpty else {
            return title
        }
        return "\(title) (\(sourceTitle))"
    }
}
