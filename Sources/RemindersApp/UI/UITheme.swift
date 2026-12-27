import AppKit
import Foundation
import RemindersCore
import SwiftUI

public enum UITheme {
    public static let popoverWidth: CGFloat = 340
    public static let popoverHeight: CGFloat = 480

    public static let overdueRed = Color.red
    public static let flagOrange = Color.orange
    public static let urgentPurple = Color.purple
    public static let tagPurple = Color.purple
    public static let dateBlue = Color.blue
    public static let priorityRed = Color.red
    public static let recurrenceTeal = Color.teal
    public static let successGreen = Color.green
    public static let destructiveRed = Color.red

    public static func popoverBackground(isTransparent: Bool) -> Color {
        if isTransparent {
            return backgroundSurface.opacity(0.28)
        }
        return backgroundSurface
    }

    public static func inputBackground(isTransparent: Bool) -> Color {
        isTransparent ? textFieldTransparentSurface : textFieldSurface
    }

    public static func hoverBackground() -> Color {
        buttonHoverSurface.opacity(0.55)
    }

    private static let backgroundSurface = dynamicSRGB(
        light: (red: 1.000, green: 1.000, blue: 1.000, alpha: 1.000),
        dark: (red: 0.118, green: 0.118, blue: 0.118, alpha: 1.000)
    )

    private static let buttonHoverSurface = dynamicSRGB(
        light: (red: 227.0 / 255.0, green: 228.0 / 255.0, blue: 230.0 / 255.0, alpha: 1.000),
        dark: (red: 64.0 / 255.0, green: 65.0 / 255.0, blue: 68.0 / 255.0, alpha: 1.000)
    )

    private static let textFieldSurface = dynamicSRGB(
        light: (red: 237.0 / 255.0, green: 237.0 / 255.0, blue: 237.0 / 255.0, alpha: 1.000),
        dark: (red: 0.161, green: 0.161, blue: 0.161, alpha: 1.000),
        darkHighContrast: (red: 51.0 / 255.0, green: 51.0 / 255.0, blue: 51.0 / 255.0, alpha: 1.000)
    )

    private static let textFieldTransparentSurface = dynamicSRGB(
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

    public static func selectedRowBackground() -> Color {
        Color.accentColor.opacity(0.14)
    }

    public static func expandedCardBackground(isTransparent: Bool) -> Color {
        if isTransparent {
            return Color.primary.opacity(0.055)
        }
        return Color(nsColor: .controlBackgroundColor)
    }

    public static func cardBorder() -> Color {
        Color.primary.opacity(0.10)
    }
}

public extension RGBAColor {
    var swiftUIColor: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

public extension RmbColorScheme {
    var swiftUIColorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Loads saved menu bar icons from the packaged SwiftPM resource bundle safely under App Sandbox,
/// with SF Symbol support and a non-recursive fallback.
public enum RmbIconRenderer {
    private static var resourceBundle: Bundle {
        if let url = Bundle.main.url(forResource: "RemindersMenuBar_RemindersApp", withExtension: "bundle"),
           let bundle = Bundle(url: url) {
            return bundle
        }
        return Bundle.module
    }

    public static func image(for icon: RmbIcon) -> NSImage {
        if icon.isSFSymbol {
            if let symbol = NSImage(systemSymbolName: icon.rawValue, accessibilityDescription: icon.displayName) {
                symbol.isTemplate = true
                return symbol
            }
        } else if let bundled = loadBundledTemplateImage(named: icon.rawValue) {
            return bundled
        }

        // Safe non-recursive fallback
        if let fallback = NSImage(systemSymbolName: "checklist", accessibilityDescription: icon.displayName) {
            fallback.isTemplate = true
            return fallback
        }
        return NSImage(size: NSSize(width: 18, height: 18))
    }

    private static func loadBundledTemplateImage(named baseName: String) -> NSImage? {
        let bundle = resourceBundle
        let url1x = bundle.url(forResource: baseName, withExtension: "png", subdirectory: "Icons")
        let url2x = bundle.url(forResource: "\(baseName)@2x", withExtension: "png", subdirectory: "Icons")

        var representations: [NSImageRep] = []
        if let url1x, let data = try? Data(contentsOf: url1x), let rep = NSBitmapImageRep(data: data) {
            rep.size = NSSize(width: 18, height: 18)
            representations.append(rep)
        }
        if let url2x, let data = try? Data(contentsOf: url2x), let rep = NSBitmapImageRep(data: data) {
            rep.size = NSSize(width: 18, height: 18)
            representations.append(rep)
        }

        guard !representations.isEmpty else { return nil }
        let image = NSImage(size: NSSize(width: 18, height: 18))
        for rep in representations {
            image.addRepresentation(rep)
        }
        image.isTemplate = true
        return image
    }
}

/// Computes which list names are duplicated across accounts/sources so UI labels disambiguate them cleanly.
public struct ListDisambiguator: Sendable {
    private let duplicateNormalizedTitles: Set<String>

    public init(lists: [ListDescriptor]) {
        var counts: [String: Int] = [:]
        for list in lists {
            let key = list.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            counts[key, default: 0] += 1
        }
        self.duplicateNormalizedTitles = Set(counts.compactMap { $0.value > 1 ? $0.key : nil })
    }

    public func needsSourceDisambiguation(for list: ListDescriptor) -> Bool {
        let key = list.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        return duplicateNormalizedTitles.contains(key) && !(list.sourceTitle ?? "").isEmpty
    }

    public func displayTitle(for list: ListDescriptor) -> String {
        list.displayTitle(includingSource: needsSourceDisambiguation(for: list))
    }
}

/// Locale-aware relative date and time formatting following system preferences (12/24h, first weekday).
public enum ReminderDateFormatter {
    public static func relativeDescription(
        for date: Date,
        hasTime: Bool,
        now: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let dateString: String
        if calendar.isDateInToday(date) {
            dateString = "Today"
        } else if calendar.isDateInTomorrow(date) {
            dateString = "Tomorrow"
        } else if calendar.isDateInYesterday(date) {
            dateString = "Yesterday"
        } else {
            let formatter = DateFormatter()
            formatter.calendar = calendar
            formatter.locale = locale
            let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
            formatter.setLocalizedDateFormatFromTemplate(sameYear ? "MMMd" : "yMMMd")
            dateString = formatter.string(from: date)
        }

        guard hasTime else { return dateString }

        let timeFormatter = DateFormatter()
        timeFormatter.calendar = calendar
        timeFormatter.locale = locale
        timeFormatter.dateStyle = .none
        timeFormatter.timeStyle = .short
        return "\(dateString), \(timeFormatter.string(from: date))"
    }

    public static func timeExampleString(
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent
    ) -> String {
        let example = calendar.date(bySettingHour: 15, minute: 0, second: 0, of: Date()) ?? Date()
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return "tomorrow at \(formatter.string(from: example).lowercased(with: locale))"
    }

    public static func nextExactHour(from date: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> Date {
        let nextHour = calendar.date(byAdding: .hour, value: 1, to: date) ?? date
        let components = calendar.dateComponents([.year, .month, .day, .hour], from: nextHour)
        return calendar.date(from: components) ?? nextHour
    }

    public static func displayHost(for url: URL) -> String {
        if url.scheme?.lowercased() == "message" {
            return "Mail"
        }
        if let host = url.host, !host.isEmpty {
            if host.lowercased().hasPrefix("www.") {
                return String(host.dropFirst(4))
            }
            return host
        }
        return url.absoluteString
    }
}
