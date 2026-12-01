#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[[ $# -eq 1 && "$1" == v* ]] || { echo "Usage: $0 v2.0.1" >&2; exit 2; }
VERSION="$(python3 "$ROOT/scripts/release-version.py" "$1")"
OUTPUT_DIR="${APP_OUTPUT_DIR:-$ROOT/app_output/native}"
APP="$OUTPUT_DIR/Cursor Highlight.app"

# This route needs no Apple account, certificate or notarization secrets.
SIGNING_IDENTITY='' APP_OUTPUT_DIR="$OUTPUT_DIR" bash "$ROOT/scripts/build-app.sh" --universal --version "$VERSION"
lipo "$APP/Contents/MacOS/CursorHighlight" -verify_arch arm64 x86_64
codesign --verify --strict "$APP"
codesign -dv "$APP" 2>&1 | grep -q 'Signature=adhoc'
for key in CFBundleShortVersionString CFBundleVersion; do
  [[ "$(/usr/libexec/PlistBuddy -c "Print :$key" "$APP/Contents/Info.plist")" == "$VERSION" ]]
done

ASSET="CursorHighlight-${VERSION}-macOS-universal.zip"
rm -f "$OUTPUT_DIR/$ASSET"
ditto -c -k --keepParent "$APP" "$OUTPUT_DIR/$ASSET"
(cd "$OUTPUT_DIR" && shasum -a 256 "$ASSET" > "$ASSET.sha256")
echo "$OUTPUT_DIR/$ASSET"
