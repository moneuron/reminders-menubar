import Foundation

public struct ExternalLink: Identifiable, Hashable, Codable, Sendable {
    public enum Source: String, Hashable, Codable, Sendable {
        case attached
        case mail
        case text
    }

    public let url: URL
    public let source: Source

    public var id: String { url.absoluteString }

    public init(url: URL, source: Source) {
        self.url = url
        self.source = source
    }
}
