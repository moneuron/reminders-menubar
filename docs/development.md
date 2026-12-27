# Development

This project is built with **Swift Package Manager** and **Swift 6.2** using Command Line Tools only (no Xcode project required), targeting **macOS 26+** with zero external dependencies.

## Package Layout

- `Sources/RemindersCore/` — pure Swift + Foundation library (models, protocols, grouping/filtering logic, natural-language input parsing, search).
- `Sources/RemindersApp/` — `RemindersMenuBar` macOS executable (EventKit adapter, preferences, AppKit/SwiftUI UI, bundled icon PNGs under `Resources/Icons/`).
- `Tests/RemindersCoreTests/` — Swift Testing suite (uses fake repositories and isolated `UserDefaults` suites).
- `Resources/` — app icon assets (`AppIcon.iconset` / `AppIcon.icns`).
- `scripts/` — build, test, `Info.plist`, and `entitlements.plist` helpers.

## Building & Running Tests

Build and ad-hoc sign the app bundle into `dist/Reminders MenuBar.app`:

```sh
./scripts/build-app.sh          # release build (-Osize)
./scripts/build-app.sh --debug  # debug build
```

Run the Swift Testing suite:

```sh
./scripts/test.sh
./scripts/test.sh --filter SomeTest
```

Both scripts automatically pin `SDKROOT` on Command Line Tools–only hosts when it is not already set:

```sh
export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
```

Set `RMB_BUILD_OUTPUT` to write `Reminders MenuBar.app` to a different output directory, or override `CLANG_MODULE_CACHE_PATH` / `SWIFTPM_MODULECACHE_OVERRIDE` to customize module cache locations (defaults under `/tmp/reminders-menubar-cache/`).

### Test Runner Flags (CLT)

`./scripts/test.sh` runs `swift test` with:

- `--build-system native --disable-sandbox`
- `--enable-swift-testing --disable-xctest --no-parallel`
- `-F` and `-rpath` pointing at `/Library/Developer/CommandLineTools/Library/Developer/Frameworks`

## Packaging, Signing & Entitlements

`./scripts/build-app.sh` assembles `dist/Reminders MenuBar.app`:

1. Compiles `RemindersMenuBar` with SwiftPM and refuses to package a binary older than any file in `Sources/` or `Package.swift`.
2. Copies `scripts/Info.plist` (`CFBundleIdentifier`: `br.com.damascenorafael.reminders-menubar`, `LSMinimumSystemVersion`: `26.0`, `LSUIElement`: `true`, `CFBundleIconFile`: `AppIcon`, `NSRemindersFullAccessUsageDescription`).
3. Builds `AppIcon.icns` via `iconutil` from `Resources/AppIcon.iconset` (or copies prebuilt `Resources/AppIcon.icns`).
4. Copies SwiftPM resource bundles (`*.bundle`, e.g. `RemindersMenuBar_RemindersApp.bundle`) into `Contents/Resources/`.
5. Ad-hoc signs with hardened runtime and verifies the bundle:

```sh
codesign --force --options runtime --timestamp=none --entitlements scripts/entitlements.plist --sign - "$APP"
codesign --verify --deep --strict "$APP"
```

`scripts/entitlements.plist` requests only:

- `com.apple.security.app-sandbox` (`true`)
- `com.apple.security.personal-information.calendars` (`true`)

## Constraints & Conventions

- **Zero external dependencies**: keep `Package.swift` free of third-party packages.
- **No `#Preview` or `@Entry` macros**: Command Line Tools hosts lack Xcode's `SwiftUIMacros` plugins, so do not use `#Preview` or `@Entry`. (`@Observable` and Swift Testing `@Test` / `#expect` are supported.)
- **English only**: use plain English strings directly in Swift source rather than string catalogs or `.lproj` bundles.
- **Asset catalogs not supported**: CLT hosts do not ship `actool`. Keep menu bar icons as monochrome `@1x`/`@2x` template PNGs in `Sources/RemindersApp/Resources/Icons/` and theme colors in Swift code.
- **Safe testing**: unit tests must use fake data and isolated `UserDefaults(suiteName:)` suites — never real reminders or real user preferences.
