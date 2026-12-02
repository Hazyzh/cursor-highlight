#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE="${1:-}"
case "$MODE" in
  screenshot) ASSET=screenshot_demo.gif ;;
  highlight) ASSET=cursor_highlight_demo.gif ;;
  *) echo 'Usage: bash scripts/make-demo.sh screenshot|highlight [frames-directory] [output.gif]' >&2; exit 2 ;;
esac
FRAMES="${2:-$ROOT/app_output/$MODE-demo-frames}"
OUTPUT="${3:-$ROOT/readmeStatic/$ASSET}"
DEMO_MODULE_CACHE="${SWIFT_DEMO_MODULE_CACHE:-$ROOT/app_output/demo-module-cache}"
command -v ffmpeg >/dev/null || { echo 'Install ffmpeg to encode the demo GIF.' >&2; exit 1; }
TASK_DEMO_DIR="$(mktemp -d "${TMPDIR:-/tmp}/cursor-highlight-demo.XXXXXX")"
trap 'rm -rf "$TASK_DEMO_DIR"' EXIT
mkdir -p "$FRAMES" "$(dirname "$OUTPUT")" "$DEMO_MODULE_CACHE"
# Documentation executables use the actual app views with isolated state; they never start screen capture.
python3 - "$ROOT" "$TASK_DEMO_DIR/Demo.swift" "$MODE" <<'PY'
from pathlib import Path
import sys
root, output = map(Path, sys.argv[1:3])
mode = sys.argv[3]
if mode == 'highlight':
    files = sorted((root/'Sources/HighlightCore').glob('*.swift'))
    files += sorted(p for p in (root/'Sources/CursorHighlight').glob('*.swift') if p.name not in ['CursorHighlightApp.swift','KeyboardShortcutSmokeTest.swift'])
    parts = [p.read_text() for p in files]
else:
    files = [root/'Sources/HighlightCore'/name for name in ['Geometry.swift','DrawingShape.swift','DrawingDocument.swift','ScreenshotSelection.swift']]
    files += [root/'Sources/CursorHighlight'/name for name in ['AnnotationRenderer.swift','ScreenshotFrameRenderer.swift','ScreenshotWindowTarget.swift','ScreenshotFeedback.swift','ScreenshotView.swift']]
    parts = [(root/'Sources/CursorHighlight/OverlayView.swift').read_text().split('@MainActor\nfinal class OverlayView',1)[0]]
    parts += [p.read_text() for p in files]
parts += [(root/'scripts/demo-canvas.swift').read_text(), (root/f'scripts/{mode}-demo.swift').read_text()]
output.write_text('\n'.join(parts).replace('import HighlightCore\n',''))
PY
"${SWIFTC:-swiftc}" -swift-version 6 -parse-as-library -Onone -target "$(uname -m)-apple-macosx13.0" \
  -module-cache-path "$DEMO_MODULE_CACHE" "$TASK_DEMO_DIR/Demo.swift" -o "$TASK_DEMO_DIR/render-demo"
"$TASK_DEMO_DIR/render-demo" "$FRAMES"
ffmpeg -hide_banner -loglevel warning -y -framerate 12 -i "$FRAMES/frame-%04d.png" \
  -filter_complex '[0:v]split[a][b];[a]palettegen=max_colors=192:stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a:diff_mode=rectangle' \
  -frames:v "$(cat "$FRAMES/frame-count.txt")" -loop 0 -final_delay 150 "$OUTPUT"
echo "$OUTPUT"
