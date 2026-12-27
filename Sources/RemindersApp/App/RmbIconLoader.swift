import AppKit
import Foundation

/// Single canonical menu bar icon loader rendering the minimal monochrome template logo (`icon-default`).
public enum RmbIconLoader {
    public static func menuBarIcon() -> NSImage {
        RmbIconRenderer.defaultMenuBarIcon()
    }
}
