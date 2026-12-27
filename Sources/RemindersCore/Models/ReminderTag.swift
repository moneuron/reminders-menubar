import Foundation

public struct ReminderTag: Identifiable, Hashable, Comparable, Codable, Sendable {
    public let id: String
    public let name: String

    public init(_ name: String) {
        self.id = name.lowercased()
        self.name = name
    }

    public static func == (lhs: ReminderTag, rhs: ReminderTag) -> Bool {
        lhs.id == rhs.id
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    public static func < (lhs: ReminderTag, rhs: ReminderTag) -> Bool {
        lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(try container.decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(name)
    }
}
