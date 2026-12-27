import AppKit
import Foundation
import RemindersCore

/// Single canonical icon loader delegating to `RmbIconRenderer` (sandbox-safe bundle lookup,
/// supports `icon-default` + all 13 legacy `RmbIcon` rawValues with safe SF Symbol fallback).
public enum RmbIconLoader {
    public static func image(for icon: RmbIcon) -> NSImage {
        RmbIconRenderer.image(for: icon)
    }
}
