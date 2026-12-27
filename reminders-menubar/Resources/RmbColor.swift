import SwiftUI

enum RmbColor {
    // Transparency-adaptive
    case backgroundTheme(isTransparent: Bool)
    case textFieldBackground(isTransparent: Bool)
    // Fixed
    case buttonHover
    case borderContrast
    case tagHighlight
    case dateHighlight
    case priorityHighlight
    case urgentHighlight
    case flaggedHighlight
    case prioritySelectedBackground
    case urgentActive
    case flaggedActive
    case confirmButtonBackground
    case upcomingSectionTitle
    case recentSectionTitle
    case expiredDate
    case destructiveAction
    case successIndicator

    var color: Color {
        switch self {
        case .backgroundTheme(let isTransparent):
            return isTransparent
                ? LegacyThemeColors.backgroundTheme.opacity(0.3)
                : LegacyThemeColors.backgroundTheme
        case .textFieldBackground(let isTransparent):
            return isTransparent
                ? LegacyThemeColors.textFieldBackgroundTransparent
                : LegacyThemeColors.textFieldBackground
        case .buttonHover:
            return LegacyThemeColors.buttonHover
        case .borderContrast:
            return LegacyThemeColors.borderContrast
        case .tagHighlight:
            return .purple
        case .dateHighlight:
            return .blue
        case .priorityHighlight:
            return .red
        case .urgentHighlight:
            return .purple
        case .flaggedHighlight:
            return .orange
        case .prioritySelectedBackground:
            return .accentColor.opacity(0.4)
        case .urgentActive:
            return .purple
        case .flaggedActive:
            return .orange
        case .confirmButtonBackground:
            return .accentColor
        case .upcomingSectionTitle:
            return .red
        case .recentSectionTitle:
            return .red
        case .expiredDate:
            return .red
        case .destructiveAction:
            return .red
        case .successIndicator:
            return .green
        }
    }

    var nsColor: NSColor {
        NSColor(color)
    }
}
