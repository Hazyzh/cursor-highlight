#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FRAMES="${1:-$ROOT/app_output/screenshot-demo-frames}"
OUTPUT="${2:-$ROOT/readmeStatic/screenshot_demo.gif}"
command -v ffmpeg >/dev/null || { echo 'Install ffmpeg to encode the demo GIF.' >&2; exit 1; }
TASK_DEMO_DIR="$(mktemp -d "${TMPDIR:-/tmp}/cursor-highlight-demo.XXXXXX")"
trap 'rm -rf "$TASK_DEMO_DIR"' EXIT
mkdir -p "$FRAMES" "$(dirname "$OUTPUT")" "$ROOT/app_output/screenshot-demo-module-cache"
# Compile a standalone documentation renderer from the actual editor, without changing the app.
python3 - "$ROOT" "$TASK_DEMO_DIR/Demo.swift" <<'PY'
from pathlib import Path
import sys
root, output = map(Path, sys.argv[1:])
files = [root/'Sources/HighlightCore'/name for name in ['Geometry.swift','DrawingShape.swift','DrawingDocument.swift','ScreenshotSelection.swift']]
files += [root/'Sources/CursorHighlight'/name for name in ['AnnotationRenderer.swift','ScreenshotFrameRenderer.swift','ScreenshotWindowTarget.swift','ScreenshotView.swift']]
parts = [(root/'Sources/CursorHighlight/OverlayView.swift').read_text().split('@MainActor\nfinal class OverlayView',1)[0]]
parts += [p.read_text() for p in files]
parts += [(root/'scripts/screenshot-demo.swift').read_text()]
output.write_text('\n'.join(parts).replace('import HighlightCore\n',''))
PY
"${SWIFTC:-swiftc}" -swift-version 6 -parse-as-library -Onone -module-cache-path "$ROOT/app_output/screenshot-demo-module-cache" "$TASK_DEMO_DIR/Demo.swift" -o "$TASK_DEMO_DIR/render-demo"
"$TASK_DEMO_DIR/render-demo" "$FRAMES"
ffmpeg -hide_banner -loglevel warning -y -framerate 12 -i "$FRAMES/frame-%04d.png" \
  -filter_complex '[0:v]split[a][b];[a]palettegen=max_colors=192:stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a:diff_mode=rectangle' \
  -frames:v "$(cat "$FRAMES/frame-count.txt")" -loop 0 -final_delay 150 "$OUTPUT"
echo "$OUTPUT"
