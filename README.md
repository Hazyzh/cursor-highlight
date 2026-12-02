# Cursor Highlight

English · [简体中文](README.zh-CN.md)

A native macOS menu-bar app for cursor highlighting, screen annotation, and screenshots. Help people follow your cursor during screen sharing, or capture a window or region, annotate it, and copy it to the clipboard.

**[Download for macOS](https://github.com/Hazyzh/cursor-highlight/releases/latest)** · Apple Silicon / Intel · macOS 13+

## Cursor highlight demo

![Follow the cursor, resize the spotlight, and show a fading trail](readmeStatic/cursor_highlight_demo.gif)

- **Focus:** press **Option-X** to start highlighting; the spotlight follows your cursor while clicks pass through.
- **Resize:** hold **Option** and scroll to adjust the spotlight around a detail or a larger area.
- **Follow:** enable the optional cursor trail to make movement easier to track; it fades when you stop.
- **Finish:** press **Escape** to end the session and keep the menu-bar app ready.

## Screenshot demo

![Select a window, annotate and confirm a screenshot was copied](readmeStatic/screenshot_demo.gif)

- **Capture:** press **Control-Command-A**, hover and click a window, or drag to select any region.
- **Annotate:** add arrows, rectangles, ellipses, pen strokes, text and mosaic redaction, with undo/redo.
- **Copy:** click Copy, press Enter, or double-click the selected image. A thumbnail with a checkmark confirms it is on the clipboard, ready to paste into another app.
- **Style:** new installations include a compact white frame, rounded corners and a soft shadow by default; change this in Settings.

Both demos use fictional sample content. Capture and mode shortcuts are configurable in **Settings → Keyboard Shortcuts**.

## Download

Open the [latest release](https://github.com/Hazyzh/cursor-highlight/releases/latest) and download **`CursorHighlight-<version>-macOS-universal.zip`**.

**One ZIP supports both Apple Silicon (M-series, arm64) and Intel (x86_64) Macs.** macOS automatically runs the matching architecture; you do not need to choose a chip-specific download. Requires **macOS 13 or later**. Unzip it and move **Cursor Highlight.app** into Applications.

The `.zip.sha256` file is an optional download-integrity checksum, not an installer. You only need the ZIP to install the app. New tagged releases use a persistent project self-signed certificate, without Apple Developer ID or notarization. Older releases may use ad-hoc signing; moving to the persistent identity requires a fresh Screen Recording grant. Matching code identity avoids per-build signature changes, but macOS may still require privacy confirmation. On first opening, macOS may require per-app approval in **System Settings → Privacy & Security → Open Anyway**; only do this if you trust the release. See [Apple's instructions](https://support.apple.com/en-us/102445).

## Usage

The app starts in the menu bar, without enabling login startup. Start a session from its menu; it resumes your last Highlight or Annotate mode, including after restarting the app.

Customize the global keyboard shortcuts in **Settings → Keyboard Shortcuts**. Click a recorder and press a combination; changes apply immediately and persist. Restore Defaults is available; duplicate/occupied proposals keep the previous settings and show an error. Escape remains the cancel/exit key. Defaults:

| Control | Behavior |
| --- | --- |
| Option-X | Resume the last selected mode / end the current session |
| Option-A | Switch between spotlight and annotation, or start annotation |
| Control-Command-A | Capture and annotate a region, then copy it to the clipboard |
| Escape | End the session; keep the menu-bar app running |
| Option-scroll in spotlight | Resize spotlight while clicks and ordinary scrolling pass through |
| Scroll in annotation | Resize spotlight |
| Left drag in annotation | Draw, move a selected shape, or resize through its handles |
| Backspace / forward delete | Delete the selected annotation |
| Command-V / Paste button | Paste an image in annotation mode |
| Command-Z / Undo button | Undo the last annotation operation |
| Shift-Command-Z / Redo button | Restore the last undone operation |

Use the floating toolbar to switch modes, tools, colors and widths. Pasted images are background content you can annotate over. Settings controls radius, background opacity, aperture animation, cursor trail and login startup. In Highlight, an optional fading trail helps viewers follow the native cursor; its original appearance and click position are preserved. There is no stationary light or cursor animation. Moving from annotation back to spotlight preserves the drawing. Ending a session, opening Settings, or quitting clears its drawings and pasted images.

Drawing tools and color tiles have full 40-point click targets. Undo groups an entire stroke, move or resize into one operation, and also supports image paste, deletion and Clear. A new edit replaces the redo branch. Undo history belongs to the current session and is cleared when the session ends.

The toolbar's collapse button hides it as a small, semi-transparent icon in the lower-right corner. Hover to make the icon fully visible and click to restore the controls. Collapsing preserves your mode and annotations, and the collapsed preference is remembered. You can also use **Show Controls** in the menu-bar menu to expand it.

Spotlight passes clicks through to other applications. Annotation accepts input across display overlays. Highlight and annotation need no Screen Recording permission and install no global keyboard event monitor. A conflicting registered shortcut is reported in the toolbar/settings; menu-bar controls remain available.

Press **Control-Command-A**, or choose **Take Screenshot** in the menu bar, then hover over a window and click to select it, or drag to select any region. A softly rounded preview with a pale-blue outer glow follows the pointer until you lock a selection. Use Select to move or replace the crop and its handles to resize it. Add arrows, pen strokes, rectangles, ellipses, mosaic regions and text, with colors, widths, undo/redo and deletion. Hold Shift while drawing an ellipse for a true circle. Drag Mosaic over an area to pixelate it; widths control block size. Text entry starts as one compact line and grows with content. Return commits text; Shift-Return inserts a new line. Click **Copy**, press Return, double-click inside the selected image, or use Command-C outside text editing to copy the annotated screenshot and finish. Escape cancels without changing the clipboard. Your previous highlight or annotation session resumes afterward.

After a successful copy, the screenshot collects into a bottom-right thumbnail card with a checkmark and **Copied to clipboard**. The card shows the actual annotated result, then disappears automatically. **Play shutter sound** in **Settings → General → Screenshots** is enabled for new users and can be turned off.

**Settings → General → Screenshots → Rounded white frame** adds white padding, rounded corners and a soft shadow. It is enabled for new users; existing saved choices for both screenshot options are preserved. The canvas grows while screenshot content keeps its native resolution.

Screenshots request Screen Recording permission on first use. Images are not automatically saved or uploaded. Select any one connected display; cross-display crops are outside the first version. See the [screenshot specification](docs/features/screenshot/spec.md).

## Build and open

Built with Swift, AppKit, SwiftUI and Core Animation. Install Xcode or a compatible Apple Command Line Tools toolchain with Swift 6.0 or later:

```sh
SIGNING_MODE=adhoc bash scripts/build-app.sh
open 'app_output/native/Cursor Highlight.app'
```

Maintainer builds and tagged releases default to the same persistent certificate without a paid Apple account. The explicit ad-hoc command above is for contributors without that private identity, not customer updates. See [signing setup and recovery](docs/signing.md). See [contributing and release instructions](CONTRIBUTING.md).

## Releases

After the native code and workflow are committed/pushed to `main`, pushing a new stable `vMAJOR.MINOR.PATCH` tag runs tests on Apple Silicon and Intel, builds a Universal ZIP, stamps its version from the tag and uploads the ZIP/checksum to GitHub Releases. Main pushes and pull requests produce CI artifacts only. See [release instructions and macOS opening limitations](CONTRIBUTING.md#tag-triggered-github-releases-no-paid-apple-account).

## Verification

```sh
swift test
SIGNING_MODE=adhoc bash scripts/build-app.sh --debug
'app_output/native/Cursor Highlight.app/Contents/MacOS/CursorHighlight' --smoke-test
```

The smoke test needs a logged-in graphical macOS session. It creates and closes actual overlay windows, verifies input modes and drawing/session cleanup, then exits. Hardware-specific release checks and verification evidence live in the [native test plan](docs/testing/native-macos.md).

[Architecture and migration documentation](docs/index.md) · [Contributing](CONTRIBUTING.md) · [MIT license](LICENSE)

## Donations and support

If Cursor Highlight helps with your presentations, teaching or screen sharing, **please start by giving the project a [Star on GitHub](https://github.com/Hazyzh/cursor-highlight)**. It helps more people discover the app and encourages continued development.

Sharing the project, reporting issues and contributing improvements are also welcome. Thank you for your support!
