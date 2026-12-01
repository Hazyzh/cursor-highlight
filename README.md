---
type: repo-overview
title: Cursor Highlight
description: Native macOS spotlight and screen annotation utility.
owner: Harry Hou
status: proposed
---

# Cursor Highlight

A native macOS menu-bar app that helps people follow your cursor during screen sharing, lessons and presentations. Built with Swift, AppKit, SwiftUI and Core Animation. Requires macOS 13 or later.

![Original interaction demo](readmeStatic/cursor_highlight_demo.gif)

The demo shows the previous Electron version. Its complete source is preserved on [`codex/init`](https://github.com/Hazyzh/cursor-highlight/tree/codex/init). The native migration is tracked in [#17](https://github.com/Hazyzh/cursor-highlight/issues/17); older v1.x releases contain the Electron application.

## Download

Open the [latest release](https://github.com/Hazyzh/cursor-highlight/releases/latest) and download **`CursorHighlight-<version>-macOS-universal.zip`**.

**One ZIP supports both Apple Silicon (M-series, arm64) and Intel (x86_64) Macs.** macOS automatically runs the matching architecture; you do not need to choose a chip-specific download. Requires **macOS 13 or later**. Unzip it and move **Cursor Highlight.app** into Applications.

The `.zip.sha256` file is an optional download-integrity checksum, not an installer. You only need the ZIP to install the app. Release builds are ad-hoc signed and not notarized; see the [first-open instructions](CONTRIBUTING.md#tag-triggered-github-releases-no-paid-apple-account).

## Build and open

Install Xcode or a compatible Apple Command Line Tools toolchain with Swift 6.0 or later:

```sh
bash scripts/build-app.sh
open 'app_output/native/Cursor Highlight.app'
```

The app starts in the menu bar, without enabling login startup. Start a session from its menu; it resumes your last Highlight or Annotate mode, including after restarting the app. Local and automated GitHub release bundles are ad-hoc signed without a paid Apple account. They are not notarized; macOS may require per-app approval on first opening. See [contributing and release instructions](CONTRIBUTING.md).

## Use

| Control | Behavior |
| --- | --- |
| Option-X | Resume the last selected mode / end the current session |
| Option-A | Switch between spotlight and annotation, or start annotation |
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

Spotlight passes clicks through to other applications. Annotation accepts input across display overlays. Ordinary operation does not record the screen or install a global keyboard event monitor. A conflicting registered shortcut is reported in the toolbar/settings; menu-bar controls remain available.

## Releases

After the native code and workflow are committed/pushed to `main`, pushing a new stable `vMAJOR.MINOR.PATCH` tag runs tests on Apple Silicon and Intel, builds a Universal ZIP, stamps its version from the tag and uploads the ZIP/checksum to GitHub Releases. Main pushes and pull requests produce CI artifacts only. See [release instructions and macOS opening limitations](CONTRIBUTING.md#tag-triggered-github-releases-no-paid-apple-account).

## Verification

```sh
swift test
bash scripts/build-app.sh --debug
'app_output/native/Cursor Highlight.app/Contents/MacOS/CursorHighlight' --smoke-test
```

The smoke test needs a logged-in graphical macOS session. It creates and closes actual overlay windows, verifies input modes and drawing/session cleanup, then exits. Hardware-specific release checks and verification evidence live in the [native test plan](docs/testing/native-macos.md).

[Architecture and migration documentation](docs/index.md) · [Contributing](CONTRIBUTING.md) · [MIT license](LICENSE)
