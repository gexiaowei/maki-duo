#!/usr/bin/env bash
# Build a styled, Retina HiDPI macOS DMG installer headlessly (no Finder/AppleScript).
# Usage:
#   scripts/create-dmg.sh --app "/path/to/Maki Duo.app" --out "/path/to/Maki-Duo.dmg" \
#       [--volname "Maki Duo"] [--background "/path/to/background.tiff"] [--volicon "/path/to/AppIcon.icns"]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

APP_PATH=""
OUT_DMG=""
VOLNAME="Maki Duo"
BACKGROUND_TIFF=""
VOLICON="$ROOT_DIR/Sources/MakiDuo/Resources/AppIcon.icns"

while (($# > 0)); do
  case "$1" in
    --app) APP_PATH="${2:?}"; shift 2 ;;
    --out) OUT_DMG="${2:?}"; shift 2 ;;
    --volname) VOLNAME="${2:?}"; shift 2 ;;
    --background) BACKGROUND_TIFF="${2:?}"; shift 2 ;;
    --volicon) VOLICON="${2:?}"; shift 2 ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

if [[ -z "$APP_PATH" || -z "$OUT_DMG" ]]; then
  echo "Usage: create-dmg.sh --app <app-bundle> --out <output.dmg> [--volname <name>] [--background <tiff>] [--volicon <icns>]" >&2
  exit 2
fi

if [[ ! -d "$APP_PATH" ]]; then
  echo "App bundle not found: $APP_PATH" >&2
  exit 1
fi

APP_NAME="$(basename "$APP_PATH")"
WORK_DIR="$(mktemp -d)"
MOUNT_POINT="$WORK_DIR/mnt"
ATTACHED_DEV=""

cleanup() {
  if [[ -n "$ATTACHED_DEV" ]]; then
    hdiutil detach -force "$ATTACHED_DEV" >/dev/null 2>&1 || true
  fi
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

if [[ -z "$BACKGROUND_TIFF" ]]; then
  mkdir -p "$WORK_DIR/assets"
  swift "$SCRIPT_DIR/generate-dmg-assets.swift" "$WORK_DIR/assets" >/dev/null
  BACKGROUND_TIFF="$WORK_DIR/assets/background.tiff"
fi

if [[ ! -f "$BACKGROUND_TIFF" ]]; then
  echo "Background TIFF not found: $BACKGROUND_TIFF" >&2
  exit 1
fi

STAGE_DIR="$WORK_DIR/stage"
umask 022
mkdir -p "$STAGE_DIR/.background" "$MOUNT_POINT"
chmod 755 "$STAGE_DIR" "$STAGE_DIR/.background"

ditto "$APP_PATH" "$STAGE_DIR/$APP_NAME"
ln -s /Applications "$STAGE_DIR/Applications"
cp "$BACKGROUND_TIFF" "$STAGE_DIR/.background/background.tiff"
chmod 755 "$STAGE_DIR/.background"
chmod 644 "$STAGE_DIR/.background/background.tiff"

if [[ -n "$VOLICON" && -f "$VOLICON" ]]; then
  cp "$VOLICON" "$STAGE_DIR/.VolumeIcon.icns"
  chmod 644 "$STAGE_DIR/.VolumeIcon.icns"
fi

# Prevent Spotlight from creating noisy index folders on the RW image
touch "$STAGE_DIR/.metadata_never_index"
chmod 644 "$STAGE_DIR/.metadata_never_index"

# Compute comfortable HFS+ image size (content size + 32 MB headroom)
content_mb="$(du -sm "$STAGE_DIR" | awk '{print $1}')"
image_mb=$((content_mb + 32))

RW_DMG="$WORK_DIR/rw.dmg"
hdiutil create \
  -volname "$VOLNAME" \
  -srcfolder "$STAGE_DIR" \
  -fs HFS+ \
  -fsargs "-c c=64,a=16,e=16" \
  -size "${image_mb}m" \
  -format UDRW \
  -ov \
  "$RW_DMG" >/dev/null

# Attach headlessly (no desktop icon, no Finder auto-open)
attach_output="$(hdiutil attach \
  -readwrite \
  -noverify \
  -noautoopen \
  -nobrowse \
  -mountpoint "$MOUNT_POINT" \
  "$RW_DMG")"

ATTACHED_DEV="$(printf '%s\n' "$attach_output" | awk '/^\/dev\/disk/ {print $1; exit}')"
if [[ -z "$ATTACHED_DEV" ]]; then
  echo "Failed to determine attached device for $RW_DMG" >&2
  printf '%s\n' "$attach_output" >&2
  exit 1
fi

# Mark custom volume icon (kHasCustomIcon = 0x0400 in FinderInfo flags at offset 8)
if [[ -f "$MOUNT_POINT/.VolumeIcon.icns" ]]; then
  xattr -wx com.apple.FinderInfo \
    "0000000000000000040000000000000000000000000000000000000000000000" \
    "$MOUNT_POINT"
fi

# Mark .background explicitly invisible (kIsInvisible = 0x4000) in addition to leading dot
xattr -wx com.apple.FinderInfo \
  "0000000000000000400000000000000000000000000000000000000000000000" \
  "$MOUNT_POINT/.background"

# Generate deterministic Finder layout (.DS_Store)
python3 "$SCRIPT_DIR/write-dmg-dsstore.py" \
  --mount "$MOUNT_POINT" \
  --volume-name "$VOLNAME" \
  --background ".background/background.tiff" \
  --width 660 \
  --height 400 \
  --titlebar-height 28 \
  --icon-size 120 \
  --text-size 13 \
  --app-name "$APP_NAME" \
  --app-x 180 \
  --app-y 212 \
  --apps-x 480 \
  --apps-y 212
chmod 644 "$MOUNT_POINT/.DS_Store"

# Remove transient system artifacts if created during mount
rm -rf "$MOUNT_POINT/.fseventsd" "$MOUNT_POINT/.Trashes" 2>/dev/null || true

sync

# Detach cleanly with retries in case mds/fseventsd holds the volume briefly
detached=0
for _ in 1 2 3 4 5; do
  if hdiutil detach "$ATTACHED_DEV" >/dev/null 2>&1; then
    detached=1
    ATTACHED_DEV=""
    break
  fi
  sleep 1
done
if ((detached == 0)); then
  hdiutil detach -force "$ATTACHED_DEV" >/dev/null
  ATTACHED_DEV=""
fi

mkdir -p "$(dirname "$OUT_DMG")"
rm -f "$OUT_DMG"
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -ov -o "$OUT_DMG" >/dev/null
hdiutil verify "$OUT_DMG" >/dev/null
