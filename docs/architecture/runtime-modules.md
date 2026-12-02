---
type: architecture
title: Native runtime modules
description: Ownership and dependency boundaries of the Swift desktop application.
owner: Harry Hou
status: proposed
---

## Responsibilities and dependencies

| Module | Owns | Dependencies and rationale | Verification |
| --- | --- | --- | --- |
| HighlightCore | Plain geometry, drawing document, grouped undo/redo history, edit state, preferences validation, session transitions and release-version ordering | Foundation for Codable data/identifiers; no sibling or UI dependencies | HighlightCoreTests |
| AppController | Shared session, preferences, display windows, polling lifecycle, login startup and user-initiated update checks | HighlightCore for behavior, AppKit and ServiceManagement for desktop integration | `--smoke-test` and manual checklist |
| OverlayView | Demand-driven annotation rendering, cached image decoding, spotlight mask and compositor-driven aperture animation; routes local input to the controller | AppController for authoritative state, Core Graphics/Core Animation for rendering | Geometry tests plus visual/input checks |
| GlobalHotKeys | Registration, conflict detection and cleanup of named command hotkeys | Carbon registered-hotkey API; does not observe all global key events | Manual shortcut/conflict checks |
| ScreenshotController / ScreenshotView / ScreenshotFeedback | Explicit screen-capture permission, frozen per-display images/window geometry, hover preview and click/free-drag selection, independent annotation document, text editing, clipboard export, nonactivating success feedback and optional shutter audio, and cleanup | ScreenCaptureKit (macOS 14+) / Core Graphics (macOS 13), AppKit, HighlightCore; ScreenshotWindowTarget adapts public window-list metadata without Accessibility access; suspends and restores existing overlays without replacing their document | Screenshot core tests, live owned-window detection and generated-image AppKit smoke test, real permission/clipboard checks |
| AnnotationRenderer | Shared rendering of geometry, cached images and text for live overlays, screenshot preview and clean raster export | HighlightCore shapes and public AppKit/Core Graphics drawing | Existing overlay previews and screenshot export smoke assertions |
| CursorTrailRenderer | Optional fading cursor trail, with no stationary marker or animation | Public Core Graphics/Core Animation drawing; AppController supplies position and preferences; preserves the foreground app's cursor | Window smoke test, owned-view previews and physical acceptance |
| SwiftUI controls / AppDelegate | Menu-bar entry, toolbar, settings and process lifecycle | AppController for commands/state; AppKit hosts SwiftUI views | Bundle smoke test and manual controls checklist |

## Ownership rules

The controller is the single owner of the session. Each display gets a separate overlay window, but drawings use one global desktop coordinate system in logical points. The renderer subtracts each display origin; backing scale affects rasterization only. On display rearrangement, shapes are rebased once using the original display containing their center. Pasted images remain behind annotations and do not intercept drawing input. Image data lives in the document; renderer caches are discarded when shapes disappear. Application monitors/timers are stopped when the session is off, asleep or terminating.

UI controls MAY update preferences and invoke controller commands. They MUST NOT own independent drawing documents or write login startup status to preferences. The core MUST NOT import AppKit/SwiftUI or call system services. Future Windows work can reuse data contracts and behavior tests while implementing its own renderer and desktop services.

The table is the boundary diagram: dependencies flow from UI/system adapters through the controller into the core; the core has no reverse dependency. A separate call graph would duplicate the composition root.

## Verification

The executable is composed in `Sources/CursorHighlight/CursorHighlightApp.swift`. Run `swift test` for core rules and follow [native verification](../testing/native-macos.md) for lifecycle and OS integration. The migration decision and rollback rationale are in [ADR-0001](../adr/0001-native-macos.md).
