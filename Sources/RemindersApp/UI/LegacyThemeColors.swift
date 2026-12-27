import AppKit
import SwiftUI

/// Dynamic light/dark sRGB colors extracted from the legacy `Colors.xcassets` catalog.
/// Kept so existing views continue to render identically without requiring `actool`.
enum LegacyThemeColors {
    static let backgroundTheme = dynamicSRGB(
        light: (red: 1.000, green: 1.000, blue: 1.000, alpha: 1.000),
        dark: (red: 0.118, green: 0.118, blue: 0.118, alpha: 1.000)
    )

    static let borderContrast = dynamicSRGB(
        light: (red: 83.0 / 255.0, green: 83.0 / 255.0, blue: 83.0 / 255.0, alpha: 1.000),
        dark: (red: 180.0 / 255.0, green: 180.0 / 255.0, blue: 180.0 / 255.0, alpha: 1.000)
    )

    static let buttonHover = dynamicSRGB(
        light: (red: 227.0 / 255.0, green: 228.0 / 255.0, blue: 230.0 / 255.0, alpha: 1.000),
        dark: (red: 64.0 / 255.0, green: 65.0 / 255.0, blue: 68.0 / 255.0, alpha: 1.000)
    )

    static let textFieldBackground = dynamicSRGB(
        light: (red: 237.0 / 255.0, green: 237.0 / 255.0, blue: 237.0 / 255.0, alpha: 1.000),
        dark: (red: 0.161, green: 0.161, blue: 0.161, alpha: 1.000),
        darkHighContrast: (red: 51.0 / 255.0, green: 51.0 / 255.0, blue: 51.0 / 255.0, alpha: 1.000)
    )

    static let textFieldBackgroundTransparent = dynamicSRGB(
        light: (red: 1.000, green: 1.000, blue: 1.000, alpha: 0.450),
        dark: (red: 0.250, green: 0.250, blue: 0.250, alpha: 0.450)
    )

    private struct SRGB {
        let red: CGFloat
        let green: CGFloat
        let blue: CGFloat
        let alpha: CGFloat
    }

    private static func dynamicSRGB(
        light: (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat),
        dark: (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat),
        darkHighContrast: (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat)? = nil
    ) -> Color {
        let lightColor = SRGB(red: light.red, green: light.green, blue: light.blue, alpha: light.alpha)
        let darkColor = SRGB(red: dark.red, green: dark.green, blue: dark.blue, alpha: dark.alpha)
        let darkHCColor = darkHighContrast.map {
            SRGB(red: $0.red, green: $0.green, blue: $0.blue, alpha: $0.alpha)
        } ?? darkColor

        let nsColor = NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [
                .aqua,
                .darkAqua,
                .accessibilityHighContrastAqua,
                .accessibilityHighContrastDarkAqua
            ])
            let resolved: SRGB
            switch match {
            case .accessibilityHighContrastDarkAqua:
                resolved = darkHCColor
            case .darkAqua:
                resolved = darkColor
            default:
                resolved = lightColor
            }
            return NSColor(
                srgbRed: resolved.red,
                green: resolved.green,
                blue: resolved.blue,
                alpha: resolved.alpha
            )
        }
        return Color(nsColor: nsColor)
    }
}
