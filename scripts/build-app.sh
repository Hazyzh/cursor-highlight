#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIGURATION=release
UNIVERSAL=false
APP_VERSION=""
SIGNING_MODE="${SIGNING_MODE:-stable}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --debug) CONFIGURATION=debug ;;
    --universal) UNIVERSAL=true ;;
    --version)
      [[ $# -ge 2 ]] || { echo "--version requires a value" >&2; exit 2; }
      APP_VERSION="$(python3 "$ROOT/scripts/release-version.py" "$2")"
      shift ;;
    *) echo "Usage: $0 [--debug] [--universal] [--version v2.0.1]" >&2; exit 2 ;;
  esac
  shift
done

cd "$ROOT"
case "$SIGNING_MODE" in
  stable) python3 "$ROOT/scripts/signing.py" ready ;;
  adhoc) ;;
  developer-id) : "${SIGNING_IDENTITY:?Set SIGNING_IDENTITY for Developer ID signing}" ;;
  *) echo "Unsupported SIGNING_MODE: $SIGNING_MODE" >&2; exit 2 ;;
esac
TASK_BUILD_DIR="${SWIFT_BUILD_DIR:-$ROOT/.build}"
OUTPUT_DIR="${APP_OUTPUT_DIR:-$ROOT/app_output/native}"
APP="$OUTPUT_DIR/Cursor Highlight.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [[ "$UNIVERSAL" == true ]]; then
  # Build slices separately so packaging also works without Xcode's xcbuild service.
  BINARIES=()
  for architecture in arm64 x86_64; do
    swift build --configuration "$CONFIGURATION" --scratch-path "$TASK_BUILD_DIR" --arch "$architecture"
    BIN_DIR="$(swift build --configuration "$CONFIGURATION" --scratch-path "$TASK_BUILD_DIR" --arch "$architecture" --show-bin-path)"
    BINARIES+=("$BIN_DIR/CursorHighlight")
  done
  lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/CursorHighlight"
else
  swift build --configuration "$CONFIGURATION" --scratch-path "$TASK_BUILD_DIR"
  BIN_DIR="$(swift build --configuration "$CONFIGURATION" --scratch-path "$TASK_BUILD_DIR" --show-bin-path)"
  cp "$BIN_DIR/CursorHighlight" "$APP/Contents/MacOS/CursorHighlight"
fi
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
if [[ -n "$APP_VERSION" ]]; then
  python3 "$ROOT/scripts/release-version.py" "$APP_VERSION" --plist "$APP/Contents/Info.plist" >/dev/null
fi
cp "$ROOT/LICENSE" "$APP/Contents/Resources/LICENSE"
cp "$ROOT/Resources/ScreenshotShutter.wav" "$APP/Contents/Resources/ScreenshotShutter.wav"

TASK_ICONSET="$(mktemp -d "${TMPDIR:-/tmp}/cursor-highlight-icon.XXXXXX")/AppIcon.iconset"
mkdir -p "$TASK_ICONSET"
trap 'rm -rf "${TASK_ICONSET%/AppIcon.iconset}"' EXIT
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$ROOT/build/icon.png" --out "$TASK_ICONSET/icon_${size}x${size}.png" >/dev/null
  doubled=$((size * 2))
  sips -z "$doubled" "$doubled" "$ROOT/build/icon.png" --out "$TASK_ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$TASK_ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
plutil -lint "$APP/Contents/Info.plist"

if [[ "$SIGNING_MODE" == stable ]]; then
  python3 "$ROOT/scripts/signing.py" sign "$APP"
elif [[ "$SIGNING_MODE" == developer-id ]]; then
  codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$APP"
else
  codesign --force --sign - "$APP"
fi
codesign --verify --strict "$APP"
echo "$APP"
