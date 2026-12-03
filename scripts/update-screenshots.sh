#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

OUT_DIR="$ROOT_DIR/assets"
mkdir -p "$OUT_DIR"

PREFS_PLIST="$HOME/Library/Preferences/com.badugisoft.gtvremote.plist"
BACKUP_DIR="$(mktemp -d)"
APP_BUNDLE="$ROOT_DIR/dist/GTV Remote.app"
APP_PID=""

cleanup() {
    if [ -n "$APP_PID" ]; then
        kill "$APP_PID" 2>/dev/null || true
        wait "$APP_PID" 2>/dev/null || true
    fi
    pkill -f "GTV Remote" 2>/dev/null || true
    if [ -f "$BACKUP_DIR/prefs.plist" ]; then
        cp "$BACKUP_DIR/prefs.plist" "$PREFS_PLIST"
    else
        rm -f "$PREFS_PLIST"
    fi
    defaults read com.badugisoft.gtvremote >/dev/null 2>&1 || true
    rm -rf "$BACKUP_DIR"
}
trap cleanup EXIT

echo "Backing up existing GTV Remote preferences..."
if [ -f "$PREFS_PLIST" ]; then
    cp "$PREFS_PLIST" "$BACKUP_DIR/prefs.plist"
fi

echo "Building GTV Remote.app..."
swift build -c release
BIN_PATH="$(swift build -c release --show-bin-path)"
SPARKLE_FRAMEWORK=".build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources" "$APP_BUNDLE/Contents/Frameworks"
cp "$BIN_PATH/GTVRemote" "$APP_BUNDLE/Contents/MacOS/GTV Remote"
chmod +x "$APP_BUNDLE/Contents/MacOS/GTV Remote"
cp "Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp "Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
ditto "$SPARKLE_FRAMEWORK" "$APP_BUNDLE/Contents/Frameworks/Sparkle.framework"
if ! otool -l "$APP_BUNDLE/Contents/MacOS/GTV Remote" | grep -q "@executable_path/../Frameworks"; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP_BUNDLE/Contents/MacOS/GTV Remote"
fi
codesign --force --sign - "$APP_BUNDLE/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices/Downloader.xpc" 2>/dev/null || true
codesign --force --sign - "$APP_BUNDLE/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices/Installer.xpc" 2>/dev/null || true
codesign --force --sign - "$APP_BUNDLE/Contents/Frameworks/Sparkle.framework/Versions/B/Autoupdate" 2>/dev/null || true
codesign --force --sign - "$APP_BUNDLE/Contents/Frameworks/Sparkle.framework/Versions/B/Updater.app" 2>/dev/null || true
codesign --force --sign - "$APP_BUNDLE/Contents/Frameworks/Sparkle.framework" 2>/dev/null || true
codesign --force --sign - "$APP_BUNDLE" 2>/dev/null || true

defaults write com.badugisoft.gtvremote gtv_app_language_v1 -string "en"

find_window_id() {
    local pid="$1"
    swift -e '
import CoreGraphics
import Foundation

let targetPID = Int32(CommandLine.arguments[1])!
let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
    exit(1)
}
var bestID: Int?
var bestArea: Double = 0
for win in list {
    guard let ownerPID = win[kCGWindowOwnerPID as String] as? Int32, ownerPID == targetPID else { continue }
    guard let bounds = win[kCGWindowBounds as String] as? [String: Any],
          let w = bounds["Width"] as? Double,
          let h = bounds["Height"] as? Double,
          let winID = win[kCGWindowNumber as String] as? Int else { continue }
    let area = w * h
    if w >= 200 && h >= 300 && area > bestArea {
        bestArea = area
        bestID = winID
    }
}
if let id = bestID {
    print(id)
    exit(0)
}
exit(1)
' "$pid"
}

capture_mode() {
    local flag="$1"
    local out_file="$2"

    pkill -f "GTV Remote" 2>/dev/null || true
    sleep 0.3

    "$APP_BUNDLE/Contents/MacOS/GTV Remote" "$flag" &
    APP_PID=$!

    local win_id=""
    for _ in $(seq 1 30); do
        if win_id="$(find_window_id "$APP_PID" 2>/dev/null)"; then
            break
        fi
        sleep 0.25
    done

    if [ -z "$win_id" ]; then
        echo "Failed to find window for $flag" >&2
        exit 1
    fi

    sleep 1.2
    screencapture -x -l "$win_id" "$out_file"
    echo "Captured $out_file (window $win_id)"

    kill "$APP_PID" 2>/dev/null || true
    wait "$APP_PID" 2>/dev/null || true
    APP_PID=""
}

capture_mode "--screenshot-main" "$OUT_DIR/remote_main.png"
capture_mode "--screenshot-quick-apps" "$OUT_DIR/quick_apps_settings.png"
capture_mode "--screenshot-shortcuts" "$OUT_DIR/keyboard_shortcuts.png"
capture_mode "--screenshot-settings" "$OUT_DIR/general_settings.png"

echo "All screenshots updated in $OUT_DIR"
