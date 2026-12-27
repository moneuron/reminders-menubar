import AppKit
import Foundation
import RemindersCore

public enum RmbIconLoader {
    private static let resourceBundle: Bundle = {
        if let url = Bundle.main.url(
            forResource: "RemindersMenuBar_RemindersApp",
            withExtension: "bundle"
        ),
           let bundle = Bundle(url: url) {
            return bundle
        }
        return Bundle.module
    }()

    public static func image(for icon: RmbIcon) -> NSImage {
        if icon.isSFSymbol,
           let symbol = NSImage(systemSymbolName: icon.rawValue, accessibilityDescription: icon.displayName) {
            symbol.isTemplate = true
            return symbol
        }

        if let bundled = loadBundledIcon(named: icon.rawValue, accessibilityDescription: icon.displayName) {
            return bundled
        }

        if icon == .minimalLogo,
           let fallbackNote = loadBundledIcon(named: RmbIcon.note1.rawValue, accessibilityDescription: icon.displayName) {
            return fallbackNote
        }

        let fallback = NSImage(
            systemSymbolName: "checklist",
            accessibilityDescription: "Reminders MenuBar"
        ) ?? NSImage(size: NSSize(width: 18, height: 18))
        fallback.isTemplate = true
        return fallback
    }

    private static func loadBundledIcon(
        named name: String,
        accessibilityDescription: String
    ) -> NSImage? {
        let url1x = resourceBundle.url(forResource: name, withExtension: "png", subdirectory: "Icons")
        let url2x = resourceBundle.url(forResource: "\(name)@2x", withExtension: "png", subdirectory: "Icons")

        var reps: [NSImageRep] = []
        if let url1x, let data = try? Data(contentsOf: url1x), let rep = NSBitmapImageRep(data: data) {
            rep.size = NSSize(width: 18, height: 18)
            reps.append(rep)
        }
        if let url2x, let data = try? Data(contentsOf: url2x), let rep = NSBitmapImageRep(data: data) {
            rep.size = NSSize(width: 18, height: 18)
            reps.append(rep)
        }

        guard !reps.isEmpty else { return nil }
        let image = NSImage(size: NSSize(width: 18, height: 18))
        for rep in reps {
            image.addRepresentation(rep)
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription
        return image
    }
}
