#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_DISPLAY_NAME="Maki Duo"
EXECUTABLE_NAME="MakiDuo"
BUNDLE_ID="com.makiduo.editor"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/dist}"
APP_BUNDLE="${APP_BUNDLE:-$OUT_DIR/${APP_DISPLAY_NAME}.app}"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
ARCH="${ARCH:-}"
if [[ -z "$ARCH" && "${UNIVERSAL:-0}" == 1 ]]; then
  ARCH="universal"
fi
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]]; then
  echo "Expected VERSION=x.y.z and a positive integer BUILD_NUMBER" >&2
  exit 1
fi
if [[ -n "$ARCH" && "$ARCH" != "arm64" && "$ARCH" != "x86_64" && "$ARCH" != "universal" ]]; then
  echo "Expected ARCH to be arm64, x86_64, universal, or unset; got '$ARCH'" >&2
  exit 1
fi

if [[ "${SKIP_TESTS:-0}" != 1 ]]; then
  echo "==> 1. Running MakiDuoCore automated unit tests..."
  swift test
else
  echo "==> 1. Skipping unit tests (SKIP_TESTS=1)"
fi

echo "==> 2. Building Release binary ($EXECUTABLE_NAME${ARCH:+, arch=$ARCH})..."
build=(swift build -c release)
case "$ARCH" in
  universal)
    build+=(--arch arm64 --arch x86_64)
    ;;
  arm64|x86_64)
    build+=(--arch "$ARCH")
    ;;
esac
"${build[@]}" --product "$EXECUTABLE_NAME"

BIN_DIR="$("${build[@]}" --show-bin-path)"
BIN_PATH="$BIN_DIR/$EXECUTABLE_NAME"
archs="$(lipo -archs "$BIN_PATH")"
case "$ARCH" in
  universal)
    [[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]] || { echo "Expected universal app, got $archs" >&2; exit 1; }
    ;;
  arm64|x86_64)
    [[ "$archs" == "$ARCH" ]] || { echo "Expected $ARCH app, got $archs" >&2; exit 1; }
    ;;
esac

echo "==> 3. Assembling macOS .app bundle at: $APP_BUNDLE"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"

cp "$ROOT_DIR/Sources/MakiDuo/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp "$ROOT_DIR/Sources/MakiDuo/Resources/Credits.html" "$APP_BUNDLE/Contents/Resources/Credits.html"
cp "$ROOT_DIR/LICENSE" "$APP_BUNDLE/Contents/Resources/LICENSE"
cp "$ROOT_DIR/THIRD_PARTY_NOTICES.md" "$APP_BUNDLE/Contents/Resources/THIRD_PARTY_NOTICES.md"
cp -R "$ROOT_DIR/Sources/MakiDuo/Resources/PreviewAssets" "$APP_BUNDLE/Contents/Resources/PreviewAssets"
cp -R "$ROOT_DIR/Sources/MakiDuo/Resources/CustomIcons" "$APP_BUNDLE/Contents/Resources/CustomIcons"

# Copy localization .lproj folders directly into Contents/Resources so macOS system chrome & L10n pick them up
cp -R "$ROOT_DIR/Sources/MakiDuoCore/Resources/zh-Hans.lproj" "$APP_BUNDLE/Contents/Resources/zh-Hans.lproj"
cp -R "$ROOT_DIR/Sources/MakiDuoCore/Resources/en.lproj" "$APP_BUNDLE/Contents/Resources/en.lproj"

# Also copy SwiftPM resource bundles if generated so Bundle.module works seamlessly too
for res_bundle in "$BIN_DIR"/*.bundle; do
  if [ -d "$res_bundle" ]; then
    cp -R "$res_bundle" "$APP_BUNDLE/Contents/Resources/"
  fi
done

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>zh-Hans</string>
    </array>
    <key>CFBundleDisplayName</key>
    <string>${APP_DISPLAY_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${EXECUTABLE_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_DISPLAY_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 gexiaowei. MIT License.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>md</string>
                <string>markdown</string>
                <string>mdown</string>
            </array>
            <key>CFBundleTypeIconFile</key>
            <string>AppIcon</string>
            <key>CFBundleTypeName</key>
            <string>Markdown Document</string>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>net.daringfireball.markdown</string>
                <string>public.plain-text</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
EOF

echo "==> 4. Ad-hoc signing ${APP_DISPLAY_NAME}.app..."
codesign --force --sign - "$APP_BUNDLE"
codesign --verify --strict --deep "$APP_BUNDLE"

echo "✅ Done! Built native macOS app: $APP_BUNDLE"
du -sh "$APP_BUNDLE"
