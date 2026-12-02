#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[[ $# -eq 1 && "$1" == v* ]] || { echo "Usage: $0 v2.0.1" >&2; exit 2; }
VERSION="$(python3 "$ROOT/scripts/release-version.py" "$1")"
OUTPUT_DIR="${APP_OUTPUT_DIR:-$ROOT/app_output/native}"
APP="$OUTPUT_DIR/Cursor Highlight.app"

# The same pinned identity is required for every customer update; never fall back to ad-hoc.
python3 "$ROOT/scripts/signing.py" ready
SIGNING_MODE=stable APP_OUTPUT_DIR="$OUTPUT_DIR" bash "$ROOT/scripts/build-app.sh" --universal --version "$VERSION"
lipo "$APP/Contents/MacOS/CursorHighlight" -verify_arch arm64 x86_64
codesign --verify --strict "$APP"
python3 "$ROOT/scripts/signing.py" verify "$APP"
for key in CFBundleShortVersionString CFBundleVersion; do
  [[ "$(/usr/libexec/PlistBuddy -c "Print :$key" "$APP/Contents/Info.plist")" == "$VERSION" ]]
done

ASSET="CursorHighlight-${VERSION}-macOS-universal.zip"
rm -f "$OUTPUT_DIR/$ASSET"
ditto -c -k --keepParent "$APP" "$OUTPUT_DIR/$ASSET"
(cd "$OUTPUT_DIR" && shasum -a 256 "$ASSET" > "$ASSET.sha256")
echo "$OUTPUT_DIR/$ASSET"
