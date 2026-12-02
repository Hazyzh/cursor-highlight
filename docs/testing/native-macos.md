---
type: test-plan
title: Native macOS verification
description: Automated evidence, platform acceptance checks and release readiness.
owner: Harry Hou
status: proposed
---

## Automated checks

Run `swift test` for geometry, topmost hit testing, edits, degenerate shapes, coordinate conversion, session cleanup, preferences and numerical release comparisons. Build the app with `bash scripts/build-app.sh`. In a logged-in graphical session, run the bundled executable with `--smoke-test`; it checks actual display-window creation, click-through flags, annotation drawing and session cleanup. This is not a substitute for physical input tests.

Run `bash -n scripts/*.sh`, `plutil -lint Resources/Info.plist`, and `codesign --verify --strict 'app_output/native/Cursor Highlight.app'` for packaging checks. `lipo <executable> -verify_arch arm64 x86_64` checks a universal build's executable slices; each slice still needs launch testing on its architecture.

For owned-view rendering evidence, add `--snapshot-directory /absolute/output/path` to `--smoke-test`. This renders the overlay, annotation toolbar, collapsed icon and settings into PNGs without capturing the user's screen. Review these in addition to real input behavior. The smoke test also checks actual control-window visibility, collapse/expand preserving a drawing, mode resume and a new controller reloading the saved active mode.

## Manual acceptance

The smoke test checks trail mode/option visibility, perceptible strokes during representative movement and complete disappearance after stopping. It asserts that the renderer contains stroke layers only, without image markers or repeating animations. Confirm that source and linked executable imports contain no native-cursor hiding or non-public WindowServer calls. Owned-view PNGs include a reference arrow for scale, without capturing the desktop.

- [ ] Launch from Finder: one menu-bar item, no unwanted Dock icon, no automatic login registration. Close the last window and confirm the app stays running.
- [ ] Cursor trail: in Highlight, move/click/type in Finder, browser and text fields while those apps keep focus. Check that native arrow/text/resize cursors remain intact and the existing blue trail follows movement. On stopping, the trail fades fully with no light, marker or diffusion left behind. Review dark/light backgrounds, screen edges, the trail toggle and Reduce Motion. Disable the trail, switch to Annotate, stop, sleep/wake, lock/unlock and quit; confirm cleanup without changing the native cursor.
- [ ] Highlight: move across displays, click/type/scroll in another app without losing focus, Option-scroll to clamp radius, and Escape/Option-X to end the session.
- [ ] Annotation: draw each tool/color/width, reverse drags, overlapping shapes, click selection, move, resize through/crossing the opposite edge, delete, paste image, clear and switch active modes. Release drags outside the originating display and over the toolbar without getting stuck.
- [ ] Click the edges of enlarged tool/color tiles and confirm selection rather than window dragging. Check Command-Z and Shift-Command-Z after strokes, moves, resizing, paste, deletion and Clear; also check with toolbar focus, while a stroke is in progress and with the toolbar collapsed. Unrelated apps must keep their own undo behavior.
- [ ] End session: drawings/images disappear, event monitoring and animations stop, prior app focus is restored when appropriate; start another session without stale content.
- [ ] Select Annotate, end with Escape, resume with Option-X and confirm Annotate returns. Relaunch, start from Settings/menu and check the same choice. Repeat for Highlight; upgrading old preferences must preserve the existing radius/tool/color.
- [ ] Collapse controls: only the small lower-right icon remains; hover brightens it and clicking restores the prior panel position without losing drawings or mode. Repeat via the menu's Show Controls command, after relaunch and after a display change. Stopping removes both control windows.
- [ ] Open settings, resize/opacity/animation controls, relaunch and confirm preferences. Enable/disable login startup, including approval-required and failed-registration states. Verify actual behavior at the next login.
- [ ] In Settings → Keyboard Shortcuts, record new toggle/annotation/screenshot combinations and verify immediate global activation, menu/toolbar labels and persistence after relaunch. Confirm the General page shows the common options without a long scroll, shortcuts are on their own page, and switching back to General cancels recording. Try the existing binding, duplicates, unmodified/Shift-only keys, external conflicts, Escape, clicking another recorder, closing Settings and switching apps. Reject invalid proposals without losing prior bindings; repair multiple startup conflicts one at a time. Restore Defaults must be atomic if a default is occupied.
- [ ] Occupy the configured toggle / annotation / screenshot shortcuts in another process before launch and check visible conflict feedback plus menu-bar fallback. Escape ownership is released when off. Verify Escape while an unrelated app is focused during an active session.
- [ ] Two or more monitors: negative origins, vertical arrangement, mixed scaling, moving the menu-bar/primary display, hot-plug and resolution changes. Check Retina sharpness, shape positions and toolbar placement.
- [ ] Fullscreen third-party applications, multiple Spaces, Mission Control, sleep/wake and display sleep. Check toolbar/overlay layering, focus and cleanup. Recheck when macOS changes window-management behavior.
- [ ] Clipboard absent, unsupported contents, oversized image; repeated image paste/clear has bounded retained resources. Denied system login changes and update failures show useful feedback.
- [ ] Update check: offline, non-200 response, invalid JSON/version, equal/older release and newer release. No download/install happens without navigating to Releases.
- [ ] VoiceOver labels and keyboard interaction for toolbar/settings; light/dark appearances and increased display scaling.

## Keyboard shortcut implementation evidence

All 57 core tests passed locally, including shortcut validation, legacy preference migration, duplicate recovery and persisted custom bindings. The AppKit smoke test passed native recorder input, actual Carbon registration, occupied-key rollback, duplicate/invalid rejection, Escape/focus cancellation, defaults and repairing multiple conflicts one at a time. Settings rendering was visually inspected. Synthetic events target owned recorder controls; physical system hotkey delivery still requires the manual acceptance checks above.

## Screenshot acceptance

The screenshot smoke test uses generated pixels and temporary owned windows; it does not capture desktop pixels, request screen access or replace the general clipboard. It checks public window-list metadata, hover/click/free-drag selection and filtering; PNG/TIFF writes and image decoding use an isolated temporary pasteboard. It runs as part of `--smoke-test`; `--snapshot-directory` adds `screenshot-editor.png` and `screenshot-export.png`. Core crop/history rules are in `ScreenshotTests`. The checks below require actual desktop interaction; do not infer them from synthetic rendering.

Local implementation evidence: the core suite and bundled native AppKit smoke tests passed. Window detection checks use actual owned windows for ordering/coordinate conversion and generated geometry for display clipping/filtering. Screenshot checks include hover/click/free-drag selection, isolated PNG/TIFF write/read, crop dimensions/orientation, Shift-circle constraints, compact text entry growth, and mosaic pixel replacement with undo/redo. Generated hover, locked-selection and editor/export images were visually inspected, and stable-certificate signature verification passed. These results do not verify a real permission grant, physical hotkeys, pasting into other apps or physical mixed-DPI capture.

- [ ] Control-Command-A and the menu's Take Screenshot work from another app and from an active highlight/annotation session. A conflicting hotkey produces feedback and leaves the menu entry usable.
- [ ] First use requests Screen Recording permission. Reject, grant, revoke and relaunch as macOS requires. Highlight/annotation remain usable without capture permission. No incomplete editor or hidden controls remain after failure.
- [ ] On entry, the pointer already previews the topmost ordinary window with a faint white tint, softly rounded pale-blue outline/outer glow and pixel dimensions, without handles/tools. Move between overlapping windows and desktop, then across displays: preview tracks/clears correctly. Click with slight hand jitter to lock, check the toolbar appears and the crop stops following. Drag from inside a detected window to freely select, then annotate and double-click/Enter to finish. Check the glow remains outside the image and all image corners are preserved in the export. No extra Accessibility prompt or Settings option is introduced.
- [ ] Verify window bounds on left/right/above/below displays with mixed scaling and negative origins. A spanning window selects only the current display portion; an obscured window exports the actual frozen visible pixels. Dock, desktop and this app's overlays must not become detected windows. A blank click or hover cannot copy or export.
- [ ] Screens freeze with this app's overlays and toolbar hidden. Select in any drag direction, move the crop, resize all eight handles, cross the opposite corner, replace the crop and try tiny selections. Check native-pixel dimension labels and sharpness at 1× / 2×.
- [ ] Draw every tool/color/width, move/resize existing annotations, delete, undo/redo and change the crop after adding annotations. Hold/release Shift during ellipse drags in all directions and at crop edges: only Shift-constrained drags produce a true circle. Use Mosaic on detailed text/images at all block sizes; verify pixelation persists in PNG/TIFF and undo restores detail. Add Chinese using an IME, Latin text, multiple lines with Shift-Return and blank text. Text entry starts as one compact line, expands to fit content, and remains inside the crop. Return commits text, and candidate confirmation must not prematurely finish editing.
- [ ] Toggle Settings → General → Screenshots → Rounded white frame, relaunch and confirm persistence. Compare its preview and exported PNG/TIFF: off retains exact crop size; on adds white padding, rounded corners and a soft uncut shadow with sharp, correctly oriented text/mosaic at 1× and 2×. Confirm cancel leaves the clipboard unchanged and all completion methods use the chosen style.
- [ ] Copy via button, Return, Command-C and double-click inside the selected image. Single clicks and double-clicks outside/no selection must not complete capture, and double-click in the text editor must still select text. Paste into Preview, Notes and a chat app: exact crop, original orientation, sharp text and annotations, no dimming, border, selection handles, dimensions or controls. During text editing, Command-C copies selected text instead.
- [ ] After a successful screenshot copy, confirm the copied screenshot collects from the selection into a bottom-right thumbnail card with a checkmark and **Copied to clipboard** on that display, with focus and clicks left to the previous app. Verify Copy, Return, Command-C and double-click; cancellation/failure produce no success signal. On fresh preferences, confirm **Play shutter sound** and **Rounded white frame** are enabled. Toggle either off, upgrade/relaunch, and confirm the saved opt-out remains off. Verify sound off is silent, on plays one camera click, and system mute is honored. The thumbnail must match the actual annotation/mosaic/frame export, preserve aspect ratio and fit the current display. Reduce Motion shows the same card directly without collection/fade animations. Start another screenshot immediately; the prior thumbnail must not enter its frozen image. Check sleep/display-change/quit cleanup and automatic dismissal.
- [ ] Seed the clipboard, cancel with Esc and the button, and confirm it is untouched. Confirm text typing undo stays in the text editor, while drawing undo stays in the screenshot document.
- [ ] Start with an existing annotation and undo history; copy/cancel the screenshot and confirm original mode, controls/collapsed state, drawing, history and appropriate foreground focus return.
- [ ] Two displays, negative/vertical origins and mixed DPI: select either display and switch to the other. Only the last display's edit is retained. Disconnect/rearrange a display, sleep, lock, switch apps or quit during both capture preparation and editing: no stale snapshot windows, stuck Escape binding or lost original drawing.

Optional screenshot framing was checked in a local 59-test run and the native smoke test: legacy/malformed option migration, persisted choice, opaque white canvas and neutral rounded corners, soft shadow pixels, unchanged content/mosaic pixels, native-density padding at 1×/2×, and framed PNG/TIFF output. Settings previews with framing off/on and the exported image were visually inspected. Actual pasting into target apps remains covered by the manual checks above.

## Performance comparison

Use the same machine, resolution/scaling and measurement duration for native and `codex/init`. Record app/installed size, memory footprint and CPU in Activity Monitor or Instruments for: menu-bar idle; spotlight tracking with ring disabled; static cursor with ring animation; many annotations; repeated open/close and image paste/clear. Do not compare a debug native build with a release Electron build. Attach measurements to #17 before claiming an improvement. Check that idle/off has no tracking timer and unchanged cursor positions do not redraw annotations.

## Release gate and evidence

### Local implementation evidence

On the Intel development workstation, Swift 6.2.3 compiled the application in Swift 6 language mode. All 43 core tests passed, including gesture-based undo/redo, cursor-trail expiry/distance bounds, history bounds, rebasing history on display changes, migration of older preference data and restoring the selected mode/collapsed controls. A universal release bundle was built; `lipo` verified both arm64 and x86_64, `vtool` reported macOS 13.0 as each slice's minimum, and strict ad-hoc signature verification passed. The bundled release executable passed the AppKit smoke test, including annotation undo/redo, actual collapsed/expanded window visibility, preserving drawings while collapsing, saved-mode reload, owned-view rendering and session cleanup. Toolbar/compact-icon/settings/overlay PNGs were inspected for layout. This does not verify physical mouse/keyboard delivery or Apple Silicon execution.

Native-cursor replacement and its private WindowServer adapter have been removed; only the fading trail remains. The previous background hide/show probe is retired; it is not a verification requirement for the current design. Cursor-trail expiry and legacy effect preference migration are covered by core tests; trail visibility, cleanup and the absence of stationary light layers are exercised by the window smoke test.

The workstation's Command Line Tools installation contains stale private ManifestAPI interfaces, a duplicate SwiftBridging module map and incomplete test-framework search configuration. Local validation used temporary copies/VFS overlays and explicit test-framework flags; no system toolchain files were changed. Standard build commands require a consistent development installation, preferably full Xcode as described in CONTRIBUTING. These temporary validation settings are not application dependencies.

The checked-in checklist is intentionally unmarked until observed on the relevant hardware. Development builds and source tests alone do not prove mixed-DPI, fullscreen, login startup, Intel/Apple Silicon runtime parity, performance improvements or Gatekeeper acceptance.

For the current ad-hoc release route, verify the tag-stamped bundle versions, both architectures, strict signature integrity and archive checksum, then test a downloaded archive on a separate machine and document any per-app Gatekeeper approval. Developer ID signing/notarization is an optional future route, not a prerequisite for these GitHub Releases. Follow [distribution instructions](../../CONTRIBUTING.md). Keep #17 open until the remaining acceptance evidence is attached and reviewed.

## Stable signing checks

Run `python3 scripts/signing.py test-continuity` to compile and sign two different native programs, compare their embedded certificate-pinned identity and verify compatibility in both directions. Run `python3 scripts/signing.py verify <app>` on the installed/package copy. The local two-program check passed with different binaries and identical designated requirements. All 20 release/signing tooling tests and the fixed-certificate app smoke test passed. A local Universal package was built, extracted, and checked for checksum, both architectures and strict certificate-pinned signature; its designated requirement matched the installed app. These checks do not prove OS authorization survives a real installed upgrade. Authorize one stable-signed version and test a second signed version without resetting TCC, including on a separate customer machine.

The previous ad-hoc evidence above describes earlier builds. New customer packages require the pinned persistent certificate; see [signing and recovery](../signing.md). GitHub Secrets are configured, but the changed workflow requires committing/pushing and an actual hosted tag run before claiming release validation.

## Release pipeline checks

Run `python3 -m unittest discover -s Tests/ReleasePipeline -v` for stable-tag validation, bundle metadata preservation and publication ordering/failure behavior using a local fake GitHub CLI. Test `scripts/package-release.sh` with an isolated `APP_OUTPUT_DIR`; inspect the archived app's versions, signature and Universal slices, and verify its checksum. This local check must not call the publisher or create a Git tag.

Workflow validation and local packaging do not prove a hosted Actions run or a live GitHub publication. The first real tag push must confirm both runner jobs, artifact transfer, token permissions and final Release assets. Follow [the runbook](../../CONTRIBUTING.md#tag-triggered-github-releases-no-paid-apple-account) for tag ordering and draft retry behavior.

## Verification

Automated commands above plus manual evidence attached to [#17](https://github.com/Hazyzh/cursor-highlight/issues/17). Review focus is input ownership, display coordinates, monitor cleanup and signed distribution. Rollback uses `codex/init` as described in [ADR-0001](../adr/0001-native-macos.md).

## README animations

`bash scripts/make-screenshot-demo.sh` creates `readmeStatic/screenshot_demo.gif` from the actual screenshot editor and fictional sample content. It requires a macOS Swift toolchain and `ffmpeg`. The standalone renderer drives window selection, rectangle/arrow/mosaic/text tools and Copy through AppKit, uses an isolated pasteboard, and never captures the desktop or changes app preferences. PNG frames stay under ignored `app_output/screenshot-demo-frames`; frame count limits prevent stale frames from entering a regenerated GIF.

Inspect the hover, annotation and final export frames before committing the GIF. Confirm labels remain readable at README width, annotations do not obscure the sample text, the optional frame is visible and the animation loops. This documentation renderer is not part of the distributed app and does not replace the screenshot acceptance checks above.

`bash scripts/make-highlight-demo.sh` replaces the legacy highlight GIF with a matching animation using the same 960 × 700 canvas, sample workspace, captions and 12 fps cadence. It renders the actual overlay, control view and trail model with isolated preferences, without starting global input tracking or creating real desktop overlays. Check spotlight movement, resize steps, visible movement trails and their disappearance after stopping. The shared implementation is in `scripts/make-demo.sh` and `scripts/demo-canvas.swift`; both public wrapper commands remain available.
