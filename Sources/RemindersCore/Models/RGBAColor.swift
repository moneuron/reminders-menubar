import Foundation

public struct RGBAColor: Hashable, Codable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public static let defaultBlue = RGBAColor(red: 0.0, green: 0.478, blue: 1.0, alpha: 1.0)
}
