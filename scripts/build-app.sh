#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="MathPicker"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
ICNS_PATH="$BUILD_DIR/AppIcon.icns"

echo "Building $APP_NAME (release) for macOS 27.0+..."
# shellcheck disable=SC2086
swift build ${SWIFT_BUILD_FLAGS:-} --package-path "$ROOT_DIR" -c release

# shellcheck disable=SC2086
BIN_PATH="$(swift build ${SWIFT_BUILD_FLAGS:-} --package-path "$ROOT_DIR" -c release --show-bin-path)/$APP_NAME"

mkdir -p "$BUILD_DIR"
rm -rf "$BUILD_DIR/AppIcon.iconset"

echo "Generating AppIcon.icns..."
swift "$ROOT_DIR/scripts/generate_icon.swift" "$ICNS_PATH"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ICNS_PATH" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP_BUNDLE/Contents/PkgInfo"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

# Auto-detect a stable signing identity so macOS preserves Accessibility permission across rebuilds.
RESOLVED_IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "$RESOLVED_IDENTITY" ]]; then
    IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
    if echo "$IDENTITIES" | grep -Fq '"MathPicker Local Dev"'; then
        RESOLVED_IDENTITY="MathPicker Local Dev"
    elif echo "$IDENTITIES" | grep -q '"Apple Development:'; then
        RESOLVED_IDENTITY="$(echo "$IDENTITIES" | sed -n 's/.*"\(Apple Development:[^"]*\)".*/\1/p' | head -n 1)"
    else
        RESOLVED_IDENTITY="-"
    fi
fi

if [[ "$RESOLVED_IDENTITY" == "-" ]]; then
    echo "WARNING: Signing with ad-hoc identity (macOS will reset Accessibility permission on rebuild). Ensure Keychain has 'MathPicker Local Dev' via ./scripts/setup-signing.sh."
else
    echo "Signing with identity: $RESOLVED_IDENTITY"
fi

codesign --force --deep --sign "$RESOLVED_IDENTITY" "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "Created verified app bundle: $APP_BUNDLE"

if [[ "${1:-}" == "--install" ]]; then
    LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    INSTALL_DIR="$HOME/Applications"
    mkdir -p "$INSTALL_DIR"
    rm -rf "$INSTALL_DIR/$APP_NAME.app"
    ditto "$APP_BUNDLE" "$INSTALL_DIR/$APP_NAME.app"
    touch "$INSTALL_DIR/$APP_NAME.app"
    # Remove the staging bundle so LaunchServices/TCC only ever sees the installed signed app.
    "$LSREGISTER" -u "$APP_BUNDLE" >/dev/null 2>&1 || true
    rm -rf "$APP_BUNDLE"
    "$LSREGISTER" -f "$INSTALL_DIR/$APP_NAME.app" >/dev/null 2>&1 || true
    echo "Installed to: $INSTALL_DIR/$APP_NAME.app"
fi
