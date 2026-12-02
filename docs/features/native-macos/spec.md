---
type: feature-spec
title: Native macOS spotlight and annotation
description: Interaction, ownership and migration contract for the native application.
owner: Harry Hou
status: proposed
risk_level: high
---

## Scope and behavior

Replace the macOS Electron entry point with an independently buildable Swift app. Preserve spotlight, animated aperture, wheel radius control, four annotation tools, three colors/widths, editing, image paste and menu-bar operation. macOS 13 is the deployment floor. Windows, recording, OCR and durable drawing-history storage are out of scope.

Sessions have three modes: off, spotlight and annotate. Spotlight MUST pass clicks to the underlying application without activating this app. Annotation MUST accept drawing input. Switching between active modes preserves annotations; ending a session clears them and restores the previously active app when appropriate. Escape ends a session; it MUST NOT terminate the menu-bar process. Option-X toggles a session, Option-A toggles annotation, and the global Escape registration exists only during a session. A conflicting shortcut MUST be reported rather than silently ignored.

## Data and boundaries

The core owns plain Codable geometry, shape ordering, selection, editing and clamped settings. It MUST NOT import AppKit or SwiftUI. Drawings use global desktop coordinates in logical points with an upward y axis. Each display window converts these into local coordinates. Display changes finish an in-flight edit before rebuilding windows. Views render state; they do not own independent copies of the drawing document.

Preferences persist, drawings do not. Remember the last active mode and resume it when the user starts another session, including after relaunch; stopping MUST NOT save off as the preferred mode. App launch itself stays idle in the menu bar. Added preference fields MUST preserve existing users' radius, colors, tools and other saved values when decoding older data.

The toolbar can collapse to a semi-transparent, clickable icon in the lower-right of the current display's visible area. Collapse/expand MUST preserve annotations, mode and focus. Remember the collapsed choice across sessions/relaunches, preserve the expanded panel position while hidden, and offer Show Controls in the menu-bar menu. Display rebuilds MUST recreate the appropriate expanded or compact control; off MUST close both panels.

## Cursor emphasis

Highlight keeps the underlying application's native cursor and optionally adds a clearly visible fading trail. The trail's existing length, brightness and decay are preserved; it is bounded in both duration and distance. There must be no stationary light, filled marker, breathing or diffusion effect. It must not hide/replace the native cursor, invoke non-public cursor-control APIs, steal focus or alter system pointer preferences. Reduce Motion disables the trail. Annotation, off and sleep stop the trail. Previously enabled light-effect preferences migrate to trail-only without losing other settings; explicitly disabled effects remain off.

## Annotation history and controls

Tool/color buttons MUST accept clicks across their complete visible tiles, not only the glyph. In annotation mode, Command-Z and Shift-Command-Z invoke undo and redo through local application input, with matching menu and toolbar actions. They MUST NOT intercept keyboard input addressed to other applications.

One complete drawing/move/resize gesture is one undo step regardless of drag-event count. Paste, delete and Clear are undoable. Selection-only/no-op gestures MUST NOT add history or discard redo. A new completed edit discards redo. Undo during a gesture cancels that gesture without removing the preceding operation. Mode changes and collapsing controls preserve history; ending the session MUST discard both drawings and history. History is bounded, and display rearrangement rebases retained snapshots along with current content so undo cannot restore stale screen coordinates.

User-enabled login startup MUST be controlled by ServiceManagement and reflect actual system status. The app MUST NOT enable login startup automatically.

## Input and failure behavior

Use registered hotkeys for commands, and observation of mouse events for passive tracking. Do not capture all global keyboard input or require accessibility access for ordinary hotkeys. In-app input is handled separately from events delivered to other apps. No screen recording is used to render a transparent overlay. The separately invoked [screenshot workflow](../screenshot/spec.md) requests screen-capture permission only on demand, suspends overlays and preserves the existing session. If any future implementation adds an event tap, its access requirements and denial behavior must be explicitly designed.

The overlay MUST stop its timers and animations when off or asleep. Display changes, missing clipboard images and shortcut conflicts MUST NOT crash the menu-bar app. Network update checks MUST parse a completed response, handle failed status codes and compare versions semantically. Updating is user initiated; downloading/installing a new version is outside the initial updater's scope.

## Implementation and rollout

Use AppKit overlay windows with a separate non-activating SwiftUI toolbar; draw static annotations on demand and animate the aperture with Core Animation. Dependencies and ownership are listed in [runtime modules](../../architecture/runtime-modules.md). Build with SwiftPM and produce an app bundle using the build script. Existing Electron code is preserved on `codex/init`; release only after validation, using the rollback strategy in [ADR-0001](../../adr/0001-native-macos.md).

## Verification

Core geometry, ordering, editing, settings and mode transitions are covered by `swift test`. Platform integration is verified using [native acceptance checks](../../testing/native-macos.md). Profile the same idle, tracking, animated and annotation scenes on both versions before claiming a resource improvement. Review fullscreen Spaces, mixed DPI, sleep/wake, hotkey conflicts and external signing evidence before release.
