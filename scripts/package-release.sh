#!/usr/bin/env bash
# Package the universal app. Release mode always requires signing and notarization.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../dist"
app="Maki Duo.app"
plist="$app/Contents/Info.plist"
version="$(plutil -extract CFBundleShortVersionString raw "$plist")"
if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$version" == "${VERSION:?Set VERSION}" ]]; then
  echo "App version $version does not match expected version $VERSION" >&2
  exit 1
fi
archs="$(lipo -archs "$app/Contents/MacOS/MakiDuo")"
[[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]] || { echo "Expected universal app, got $archs" >&2; exit 1; }
codesign --verify --deep --strict "$app"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
case "${1:-}" in
  --test)
    out="test-packages"
    name="Maki-Duo-$version-universal-test"
    ;;
  "")
    out="release"
    name="Maki-Duo-$version-universal"
    if [[ -z "${SIGNING_KEYCHAIN:-}" || -z "${SIGNING_IDENTITY:-}" || -z "${ASC_KEY_PATH:-}" || -z "${ASC_KEY_ID:-}" || -z "${ASC_ISSUER_ID:-}" ]]; then
      echo "Missing signing or notarization credentials" >&2
      exit 1
    fi
    sign=(codesign --timestamp --keychain "$SIGNING_KEYCHAIN" --sign "$SIGNING_IDENTITY")
    auth=(--key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")
    "${sign[@]}" --force --options runtime "$app"
    codesign --verify --deep --strict --verbose=2 "$app"
    codesign -dv --verbose=4 "$app" 2>&1 | grep -Fx 'TeamIdentifier=N9XXAPACM7'
    ;;
  *) echo 'Usage: package-release.sh [--test]' >&2; exit 2 ;;
esac

mkdir "$work/image"
ditto "$app" "$work/image/$app"
ln -s /Applications "$work/image/Applications"
dmg="$work/$name.dmg"
hdiutil create -volname 'Maki Duo' -srcfolder "$work/image" -format UDZO "$dmg"
hdiutil verify "$dmg"
if [[ "$out" == release ]]; then
  "${sign[@]}" "$dmg"
  # Apple scans the contained app too. Staple both the image and the app for the ZIP.
  xcrun notarytool submit "$dmg" "${auth[@]}" --wait --timeout 45m --output-format json > "$work/result.json"
  cat "$work/result.json"
  if [[ "$(plutil -extract status raw "$work/result.json")" != Accepted ]]; then
    xcrun notarytool log "$(plutil -extract id raw "$work/result.json")" "${auth[@]}"
    exit 1
  fi
  for item in "$dmg" "$app"; do
    xcrun stapler staple "$item"
    xcrun stapler validate "$item"
  done
  spctl --assess --type execute --verbose=2 "$app"
fi
ditto -c -k --keepParent "$app" "$work/$name.zip"
mkdir -p "$out"
mv "$dmg" "$work/$name.zip" "$out/"
cd "$out"
shasum -a 256 "$name.dmg" "$name.zip" > SHA256SUMS.txt
shasum -a 256 -c SHA256SUMS.txt
