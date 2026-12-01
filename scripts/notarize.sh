#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${APP_OUTPUT_DIR:-$ROOT/app_output/native}/Cursor Highlight.app"
: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool keychain profile}"
if ! codesign -dv "$APP" 2>&1 | /usr/bin/grep -q 'Authority=Developer ID Application'; then
  echo "Build with SIGNING_IDENTITY set to a Developer ID Application identity first." >&2
  exit 1
fi
ARCHIVE="${APP%/*}/CursorHighlight-notarization.zip"
ditto -c -k --keepParent "$APP" "$ARCHIVE"
xcrun notarytool submit "$ARCHIVE" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose "$APP"
