#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="MathPicker"
VERSION="${1:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT_DIR/Resources/Info.plist")}"
VOLUME_NAME="$APP_NAME $VERSION"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/build}"
OUTPUT_DMG="$OUTPUT_DIR/${APP_NAME}-${VERSION}.dmg"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mathpicker-dmg.XXXXXX")"
MOUNT_DIR=""

cleanup() {
    if [[ -n "$MOUNT_DIR" && -d "$MOUNT_DIR" ]]; then
        hdiutil detach "$MOUNT_DIR" -quiet 2>/dev/null || hdiutil detach "$MOUNT_DIR" -force -quiet 2>/dev/null || true
    fi
    rm -rf "$WORK_DIR"
}
trap cleanup EXIT

STAGE_DIR="$WORK_DIR/stage"
APP_BUNDLE="$STAGE_DIR/$APP_NAME.app"
BG_DIR="$WORK_DIR/bg"
ICNS_PATH="$WORK_DIR/AppIcon.icns"
RW_DMG="$WORK_DIR/${APP_NAME}-${VERSION}-rw.dmg"

if [[ -n "${PREBUILT_BIN:-}" && -x "${PREBUILT_BIN}" ]]; then
    BIN_PATH="$PREBUILT_BIN"
    echo "Using prebuilt release binary: $BIN_PATH"
else
    echo "Building $APP_NAME $VERSION (release)..."
    # shellcheck disable=SC2086
    swift build ${SWIFT_BUILD_FLAGS:-} --package-path "$ROOT_DIR" -c release
    # shellcheck disable=SC2086
    BIN_PATH="$(swift build ${SWIFT_BUILD_FLAGS:-} --package-path "$ROOT_DIR" -c release --show-bin-path)/$APP_NAME"
fi

echo "Generating AppIcon.icns..."
swift "$ROOT_DIR/scripts/generate_icon.swift" "$ICNS_PATH"

echo "Assembling $APP_NAME.app ($VERSION)..."
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"
cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP_BUNDLE/Contents/Info.plist"
cp "$ICNS_PATH" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP_BUNDLE/Contents/PkgInfo"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

# Auto-detect best signing identity: explicit SIGN_IDENTITY -> Developer ID -> MathPicker Local Dev -> Apple Development -> ad-hoc.
RESOLVED_IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "$RESOLVED_IDENTITY" ]]; then
    IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
    if echo "$IDENTITIES" | grep -q '"Developer ID Application:'; then
        RESOLVED_IDENTITY="$(echo "$IDENTITIES" | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -n 1)"
    elif echo "$IDENTITIES" | grep -Fq '"MathPicker Local Dev"'; then
        RESOLVED_IDENTITY="MathPicker Local Dev"
    elif echo "$IDENTITIES" | grep -q '"Apple Development:'; then
        RESOLVED_IDENTITY="$(echo "$IDENTITIES" | sed -n 's/.*"\(Apple Development:[^"]*\)".*/\1/p' | head -n 1)"
    else
        RESOLVED_IDENTITY="-"
    fi
fi

if [[ "$RESOLVED_IDENTITY" == "-" ]]; then
    echo "WARNING: Signing with ad-hoc identity (no Developer ID or 'MathPicker Local Dev' certificate found)."
    codesign --force --deep --sign "-" "$APP_BUNDLE"
elif [[ "$RESOLVED_IDENTITY" == "Developer ID Application:"* ]]; then
    echo "Signing $APP_NAME.app with Developer ID (hardened runtime + timestamp): $RESOLVED_IDENTITY"
    codesign --force --deep --options runtime --timestamp --sign "$RESOLVED_IDENTITY" "$APP_BUNDLE"
else
    echo "Signing $APP_NAME.app with identity: $RESOLVED_IDENTITY"
    codesign --force --deep --sign "$RESOLVED_IDENTITY" "$APP_BUNDLE"
fi
codesign --verify --deep --strict "$APP_BUNDLE"

echo "Generating HiDPI DMG background artwork..."
swift "$ROOT_DIR/scripts/generate_dmg_background.swift" "$BG_DIR" "$VERSION"
mkdir -p "$STAGE_DIR/.background"
/usr/bin/tiffutil -cathidpicheck \
    "$BG_DIR/background_1x.png" \
    "$BG_DIR/background_2x.png" \
    -out "$STAGE_DIR/.background/background.tiff"

# Standard drag-and-drop Applications symlink
ln -s /Applications "$STAGE_DIR/Applications"

# Ensure no stale volume with the same name is mounted
if [[ -d "/Volumes/$VOLUME_NAME" ]]; then
    hdiutil detach "/Volumes/$VOLUME_NAME" -quiet 2>/dev/null || hdiutil detach "/Volumes/$VOLUME_NAME" -force -quiet 2>/dev/null || true
fi

echo "Creating temporary writable disk image..."
hdiutil create \
    -srcfolder "$STAGE_DIR" \
    -volname "$VOLUME_NAME" \
    -fs HFS+ \
    -fsargs "-c c=64,a=16,e=16" \
    -format UDRW \
    -size 64m \
    "$RW_DMG" >/dev/null

echo "Mounting disk image to configure Finder window layout..."
ATTACH_OUT="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG")"
MOUNT_DIR="$(echo "$ATTACH_OUT" | sed -n 's|.*\(/Volumes/.*\)|\1|p' | tail -n 1)"
if [[ -z "$MOUNT_DIR" || ! -d "$MOUNT_DIR" ]]; then
    echo "ERROR: Failed to determine mounted DMG path." >&2
    exit 1
fi

mkdir -p "$MOUNT_DIR/.fseventsd"
touch "$MOUNT_DIR/.fseventsd/no_log"
rm -rf "$MOUNT_DIR/.Trashes"

echo "Styling Finder window (660x420 HiDPI, drag-and-drop layout)..."
open -g -a Finder >/dev/null 2>&1 || true
STYLE_OK=0
for attempt in 1 2 3; do
    if /usr/bin/osascript <<EOF
tell application "Finder"
    tell disk "$VOLUME_NAME"
        open
        delay 1
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {160, 140, 820, 588}
        close
        open
        delay 1
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {160, 140, 820, 588}
        set theViewOptions to the icon view options of container window
        set arrangement of theViewOptions to not arranged
        set icon size of theViewOptions to 120
        set text size of theViewOptions to 13
        set shows icon preview of theViewOptions to true
        set background picture of theViewOptions to file ".background:background.tiff"
        set position of item "$APP_NAME.app" of container window to {176, 204}
        set position of item "Applications" of container window to {484, 204}
        update without registering applications
        delay 3
        close
    end tell
end tell
EOF
    then
        STYLE_OK=1
        break
    fi
    echo "Finder styling attempt $attempt failed; retrying..." >&2
    sleep 2
done

if [[ "$STYLE_OK" -ne 1 ]]; then
    echo "ERROR: Finder AppleScript styling failed after 3 attempts." >&2
    exit 1
fi

sleep 2
sync

# Lock .DS_Store before detaching so macOS 27 Finder cannot reset backgroundType on unmount.
if [[ -f "$MOUNT_DIR/.DS_Store" ]]; then
    chflags uchg "$MOUNT_DIR/.DS_Store"
fi

# Copy custom volume icon and hide metadata after Finder finishes styling.
cp "$ICNS_PATH" "$MOUNT_DIR/.VolumeIcon.icns"
if command -v SetFile >/dev/null 2>&1; then
    SetFile -a C "$MOUNT_DIR"
    SetFile -a V "$MOUNT_DIR/.background" "$MOUNT_DIR/.VolumeIcon.icns"
fi
sync

echo "Detaching writable image..."
for _ in 1 2 3 4 5; do
    if hdiutil detach "$MOUNT_DIR" -quiet 2>/dev/null; then
        MOUNT_DIR=""
        break
    fi
    sleep 1
done
if [[ -n "$MOUNT_DIR" ]]; then
    hdiutil detach "$MOUNT_DIR" -force -quiet
    MOUNT_DIR=""
fi

mkdir -p "$OUTPUT_DIR"
rm -f "$OUTPUT_DMG"

echo "Compressing final read-only DMG..."
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$OUTPUT_DMG" >/dev/null

if [[ "$RESOLVED_IDENTITY" == "Developer ID Application:"* ]]; then
    echo "Signing DMG with Developer ID..."
    codesign --force --timestamp --sign "$RESOLVED_IDENTITY" "$OUTPUT_DMG"
fi

echo "Verifying DMG integrity..."
hdiutil verify "$OUTPUT_DMG" >/dev/null

# Also ensure Finder's Spotlight/LaunchServices only tracks the installed app
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -d "$HOME/Applications/$APP_NAME.app" ]]; then
    "$LSREGISTER" -f "$HOME/Applications/$APP_NAME.app" >/dev/null 2>&1 || true
fi

DMG_SIZE="$(du -h "$OUTPUT_DMG" | awk '{print $1}')"
echo "Created verified DMG release: $OUTPUT_DMG ($DMG_SIZE)"
