#!/usr/bin/env bash
# Package per-architecture (or universal) app bundles. Release mode always requires signing and notarization.
set -euo pipefail
umask 077
script_dir="$(cd "$(dirname "$0")" && pwd)"
cd "$script_dir/../dist"

mode="${1:-}"
case "$mode" in
  --test)
    out="test-packages"
    suffix="-test"
    ;;
  "")
    out="release"
    suffix=""
    if [[ -z "${SIGNING_KEYCHAIN:-}" || -z "${SIGNING_IDENTITY:-}" || -z "${ASC_KEY_PATH:-}" || -z "${ASC_KEY_ID:-}" || -z "${ASC_ISSUER_ID:-}" ]]; then
      echo "Missing signing or notarization credentials" >&2
      exit 1
    fi
    sign=(codesign --timestamp --keychain "$SIGNING_KEYCHAIN" --sign "$SIGNING_IDENTITY")
    auth=(--key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")
    ;;
  *) echo 'Usage: package-release.sh [--test]' >&2; exit 2 ;;
esac

if [[ -n "${ARCHS:-}" ]]; then
  read -r -a target_archs <<< "$ARCHS"
elif [[ -d "arm64/Maki Duo.app" || -d "x86_64/Maki Duo.app" ]]; then
  target_archs=(arm64 x86_64)
else
  target_archs=(universal)
fi

rm -rf "$out"
mkdir -p "$out"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

dmg_assets="$work/dmg-assets"
mkdir -p "$dmg_assets"
swift "$script_dir/generate-dmg-assets.swift" "$dmg_assets" >/dev/null
dmg_bg="$dmg_assets/background.tiff"

checksum_files=()
for arch in "${target_archs[@]}"; do
  case "$arch" in
    universal)
      app="Maki Duo.app"
      ;;
    arm64|x86_64)
      app="$arch/Maki Duo.app"
      ;;
    *)
      echo "Unsupported architecture: $arch" >&2
      exit 1
      ;;
  esac

  if [[ ! -d "$app" ]]; then
    echo "Missing app bundle: dist/$app" >&2
    exit 1
  fi

  plist="$app/Contents/Info.plist"
  version="$(plutil -extract CFBundleShortVersionString raw "$plist")"
  if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$version" == "${VERSION:?Set VERSION}" ]]; then
    echo "App version $version ($arch) does not match expected version $VERSION" >&2
    exit 1
  fi

  archs="$(lipo -archs "$app/Contents/MacOS/MakiDuo")"
  case "$arch" in
    universal)
      [[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]] || { echo "Expected universal app, got $archs" >&2; exit 1; }
      ;;
    arm64|x86_64)
      [[ "$archs" == "$arch" ]] || { echo "Expected $arch app, got $archs" >&2; exit 1; }
      ;;
  esac

  codesign --verify --deep --strict "$app"

  name="Maki-Duo-$version-$arch$suffix"
  stage="$work/$arch"
  mkdir -p "$stage"
  app_copy="$stage/Maki Duo.app"
  ditto "$app" "$app_copy"

  if [[ "$out" == release ]]; then
    "${sign[@]}" --force --options runtime "$app_copy"
    codesign --verify --deep --strict --verbose=2 "$app_copy"
    codesign -dv --verbose=4 "$app_copy" 2>&1 | grep -Fx 'TeamIdentifier=N9XXAPACM7'
  fi

  dmg="$stage/$name.dmg"
  "$script_dir/create-dmg.sh" \
    --app "$app_copy" \
    --out "$dmg" \
    --volname 'Maki Duo' \
    --background "$dmg_bg"

  if [[ "$out" == release ]]; then
    "${sign[@]}" "$dmg"
    # Apple scans the contained app too. Staple both the image and the app for the ZIP.
    xcrun notarytool submit "$dmg" "${auth[@]}" --wait --timeout 45m --output-format json > "$stage/result.json"
    cat "$stage/result.json"
    if [[ "$(plutil -extract status raw "$stage/result.json")" != Accepted ]]; then
      xcrun notarytool log "$(plutil -extract id raw "$stage/result.json")" "${auth[@]}"
      exit 1
    fi
    for item in "$dmg" "$app_copy"; do
      xcrun stapler staple "$item"
      xcrun stapler validate "$item"
    done
    spctl --assess --type execute --verbose=2 "$app_copy"
  fi

  ditto -c -k --keepParent "$app_copy" "$stage/$name.zip"
  mv "$dmg" "$stage/$name.zip" "$out/"
  checksum_files+=("$name.dmg" "$name.zip")
done

cd "$out"
shasum -a 256 "${checksum_files[@]}" > SHA256SUMS.txt
shasum -a 256 -c SHA256SUMS.txt
