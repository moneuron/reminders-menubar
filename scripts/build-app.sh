#!/bin/zsh
# Builds and ad-hoc signs dist/Reminders MenuBar.app for local macOS use (host architecture).
#
# Usage:
#   ./scripts/build-app.sh              — release build into dist/Reminders MenuBar.app
#   ./scripts/build-app.sh --debug      — debug build into dist/Reminders MenuBar.app
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIGURATION="release"
for arg in "$@"; do
    case "$arg" in
        --debug) CONFIGURATION="debug" ;;
        --release) CONFIGURATION="release" ;;
        *) echo "Unknown option: $arg" >&2; exit 1 ;;
    esac
done

# Pin SDKROOT to MacOSX26.5.sdk on CLT-only hosts targeting macOS 26.
if [[ -z "${SDKROOT:-}" ]]; then
    if [[ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" && ! -d "/Applications/Xcode.app" ]]; then
        export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
    fi
fi

export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-/tmp/reminders-menubar-cache/clang}"
export SWIFTPM_MODULECACHE_OVERRIDE="${SWIFTPM_MODULECACHE_OVERRIDE:-/tmp/reminders-menubar-cache/swift}"
mkdir -p "$CLANG_MODULE_CACHE_PATH" "$SWIFTPM_MODULECACHE_OVERRIDE"

BUILD_FLAGS=(-c "$CONFIGURATION" --build-system native --disable-sandbox)

echo "Building RemindersMenuBar ($CONFIGURATION)..."
swift build "${BUILD_FLAGS[@]}" --product RemindersMenuBar
BIN_DIR="$(swift build "${BUILD_FLAGS[@]}" --show-bin-path)"
BINARY="$BIN_DIR/RemindersMenuBar"

if [[ ! -x "$BINARY" ]]; then
    echo "error: swift build did not produce $BINARY" >&2
    exit 1
fi

STALE="$(find Sources Package.swift -type f \( -name '*.swift' -o -name Package.swift \) -newer "$BINARY" | head -1 || true)"
if [[ -n "$STALE" ]]; then
    echo "error: $BINARY is older than $STALE — refusing to package a stale build" >&2
    exit 1
fi

OUT_DIR="${RMB_BUILD_OUTPUT:-dist}"
APP="$OUT_DIR/Reminders MenuBar.app"
rm -rf "$APP"
mkdir -p \
    "$APP/Contents/MacOS" \
    "$APP/Contents/Resources"

cp "$BINARY" "$APP/Contents/MacOS/RemindersMenuBar"
chmod 755 "$APP/Contents/MacOS/RemindersMenuBar"

cp scripts/Info.plist "$APP/Contents/Info.plist"

# Bundle AppIcon.icns from Resources/AppIcon.iconset (or prebuilt Resources/AppIcon.icns) if present.
if [[ -d "Resources/AppIcon.iconset" ]]; then
    iconutil -c icns "Resources/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
elif [[ -f "Resources/AppIcon.icns" ]]; then
    cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

# Copy SwiftPM resource bundles (e.g. RemindersMenuBar_RemindersApp.bundle) into Contents/Resources/.
setopt local_options null_glob
for bundle in "$BIN_DIR"/*.bundle; do
    cp -R "$bundle" "$APP/Contents/Resources/"
done

echo "Ad-hoc signing $APP..."
codesign --force --options runtime --timestamp=none --entitlements scripts/entitlements.plist --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "Signed and verified $APP"
