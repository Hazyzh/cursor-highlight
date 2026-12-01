#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[[ $# -eq 2 && "$1" == v* ]] || { echo "Usage: $0 v2.0.1 /path/to/artifacts" >&2; exit 2; }
TAG="$1"
VERSION="$(python3 "$ROOT/scripts/release-version.py" "$TAG")"
ARTIFACT_DIR="$(cd "$2" && pwd)"
ASSET="CursorHighlight-${VERSION}-macOS-universal.zip"
[[ -s "$ARTIFACT_DIR/$ASSET" && -s "$ARTIFACT_DIR/$ASSET.sha256" ]]
EXPECTED="$(shasum -a 256 "$ARTIFACT_DIR/$ASSET" | cut -d ' ' -f 1)  $ASSET"
[[ "$(cat "$ARTIFACT_DIR/$ASSET.sha256")" == "$EXPECTED" ]] || { echo "Release checksum mismatch" >&2; exit 1; }

NOTES="$(mktemp)"
trap 'rm -f "$NOTES"' EXIT
cat > "$NOTES" <<EOF
Native Cursor Highlight for **macOS 13 or later**.

**Download only $ASSET. One ZIP supports both Apple Silicon (M-series, arm64) and Intel (x86_64) Macs.** macOS automatically runs the matching architecture; you do not need to choose a chip-specific download.

Unzip it and move **Cursor Highlight.app** into Applications. The accompanying **$ASSET.sha256** file is an optional download-integrity checksum, not an installer; it is not required to install the app.

This build uses **ad-hoc signing**. It is **not Developer ID signed or notarized by Apple**. After attempting to open the app, macOS may require you to approve this specific app in **System Settings → Privacy & Security → Open Anyway**. Only do this if you trust this release; managed Macs may prohibit overrides. See [Apple's instructions](https://support.apple.com/en-us/102445). Do not disable Gatekeeper globally.

The app's **Check for Updates** opens GitHub Releases when a newer stable release is available; downloading and replacing the app remains manual.
EOF

if DRAFT="$(gh release view "$TAG" --json isDraft --jq .isDraft 2>/dev/null)"; then
  [[ "$DRAFT" == true ]] || { echo "Release $TAG is already published; refusing to replace its assets. Use a new version tag." >&2; exit 1; }
else
  gh release create "$TAG" --verify-tag --draft --title "Cursor Highlight $VERSION" --notes-file "$NOTES" --generate-notes
fi
# An upload failure leaves a draft; /releases/latest cannot advertise incomplete assets.
gh release upload "$TAG" "$ARTIFACT_DIR/$ASSET" "$ARTIFACT_DIR/$ASSET.sha256" --clobber
gh release edit "$TAG" --draft=false --latest
