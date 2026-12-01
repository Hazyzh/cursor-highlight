---
type: adr
title: Native macOS application
description: Replace the Electron runtime with a Swift macOS application.
owner: Harry Hou
status: proposed
risk_level: critical
---

## Context and decision

Issue [#17](https://github.com/Hazyzh/cursor-highlight/issues/17) requests a native macOS app. The user accepts maintaining a separate native Windows implementation in the future. Use Swift, AppKit for overlay/input control, SwiftUI for controls, and Core Graphics/Core Animation for drawing. Keep geometry and session state independent of the windowing framework.

## Alternatives and consequences

Electron retains one cross-platform implementation but carries a browser runtime. A WKWebView host retains existing Canvas code but also retains a second UI runtime and a native/JavaScript bridge. Native Swift removes both, at the cost of rewriting rendering and separately implementing Windows. No measured performance improvement is assumed before comparison.

## Migration and rollback

The complete Electron snapshot, including previously uncommitted changes, is preserved on `codex/init` at `9ffb22f`. Native code is developed on `main` at the user's request. Publishing a release remains a separate step after the [verification checklist](../testing/native-macos.md). Roll back using an isolated checkout of `codex/init`; never reset a working tree containing user changes.

## Review points

Review input pass-through, global shortcut ownership, multi-display coordinate conversion, event-monitor cleanup and signing/notarization on real hardware. Status remains proposed until the implementation and release evidence are reviewed.

## Cursor emphasis strategy

Keep the foreground application's native cursor with an optional fading trail and no stationary light. This preserves the arrow, text cursor and resize cursors that communicate the underlying app's interaction state. Passive Highlight must keep focus and click delivery with that app.

The user rejected the compatibility risk of replacing the system cursor through non-public WindowServer interfaces. That adapter and its visibility probe have been removed. Cursor emphasis must use public AppKit/Core Graphics/Core Animation drawing only; it must not hide or replace the native cursor or change global Accessibility pointer settings. Prior successful cursor-hiding experiments do not change this boundary.

The user chose to remove the companion light and diffusion animations, keeping only the existing trail. Preserve its visibility and fading behavior, and leave nothing beside the stationary cursor once the trail expires. Respect Reduce Motion by omitting the trail. Stopping, sleeping or leaving Highlight must remove the trail. Verify through the window smoke test, source/linkage checks for removed cursor-control calls, and the [physical acceptance checklist](../testing/native-macos.md).

## Verification

`swift test`, `scripts/build-app.sh`, and [native acceptance checks](../testing/native-macos.md). Runtime boundaries are inventoried in [runtime modules](../architecture/runtime-modules.md).
