import AppKit
import Combine
import HighlightCore

@main
enum CursorHighlightApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private var smokeDomain: String?
    private lazy var controller: AppController = {
        if ProcessInfo.processInfo.arguments.contains("--smoke-test") {
            let domain = "com.hazyzh.CursorHighlight.smoke.\(UUID().uuidString)"
            smokeDomain = domain
            return AppController(defaults: UserDefaults(suiteName: domain)!)
        }
        return AppController()
    }()
    private var statusItem: NSStatusItem?
    private var highlightItem: NSMenuItem?
    private var annotateItem: NSMenuItem?
    private var controlsItem: NSMenuItem?
    private var screenshotItem: NSMenuItem?
    private var shortcutObservation: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "cursorarrow.rays", accessibilityDescription: "Cursor Highlight")
        status.button?.toolTip = "Cursor Highlight"
        let menu = NSMenu()
        menu.delegate = self
        highlightItem = add(controller.startSessionTitle, action: #selector(toggle), to: menu)
        annotateItem = add("Annotate", action: #selector(annotate), to: menu)
        screenshotItem = add("Take Screenshot", action: #selector(takeScreenshot), to: menu)
        controlsItem = add("Show Controls", action: #selector(showControls), to: menu)
        menu.addItem(.separator())
        add("Settings…", action: #selector(settings), to: menu)
        add("Check for Updates…", action: #selector(updates), to: menu)
        add("About Cursor Highlight", action: #selector(about), to: menu)
        menu.addItem(.separator())
        add("Quit Cursor Highlight", action: #selector(quit), to: menu)
        status.menu = menu
        statusItem = status
        installMainMenu()
        controller.start()
        shortcutObservation = controller.$preferences.map(\.shortcuts).removeDuplicates().sink { [weak self] shortcuts in
            self?.updateShortcutLabels(shortcuts)
        }
        if ProcessInfo.processInfo.arguments.contains("--smoke-test") { runSmokeTest() }
        else if ProcessInfo.processInfo.arguments.contains("--settings") { controller.showSettings() }
    }

    @discardableResult
    private func add(_ title: String, action: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    private func installMainMenu() {
        let main = NSMenu()
        let application = NSMenuItem()
        let applicationMenu = NSMenu()
        application.submenu = applicationMenu
        add("Quit Cursor Highlight", action: #selector(quit), to: applicationMenu).keyEquivalent = "q"
        main.addItem(application)
        let edit = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        edit.submenu = editMenu
        add("Undo", action: #selector(undoDrawing), to: editMenu).keyEquivalent = "z"
        let redo = add("Redo", action: #selector(redoDrawing), to: editMenu)
        redo.keyEquivalent = "z"
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        for (title, action, key) in [("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"),
                                     ("Select All", #selector(NSText.selectAll(_:)), "a")] {
            editMenu.addItem(withTitle: title, action: action, keyEquivalent: key)
        }
        main.addItem(edit)
        NSApp.mainMenu = main
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateShortcutLabels(controller.preferences.shortcuts)
        highlightItem?.state = controller.session.mode == .off ? .off : .on
        annotateItem?.state = controller.session.mode == .annotate ? .on : .off
        controlsItem?.isEnabled = controller.session.mode != .off
    }

    private func updateShortcutLabels(_ shortcuts: ShortcutBindings) {
        let toggleTitle = controller.session.mode == .off ? controller.startSessionTitle : "Stop Session"
        highlightItem?.title = toggleTitle + " · " + shortcuts.toggle.displayString
        annotateItem?.title = "Annotate · " + shortcuts.annotate.displayString
        screenshotItem?.title = "Take Screenshot · " + shortcuts.screenshot.displayString
        statusItem?.button?.toolTip = "Cursor Highlight · " + shortcuts.toggle.displayString
    }

    @objc private func toggle() { controller.toggle() }
    @objc private func annotate() { controller.toggleAnnotation() }
    @objc private func takeScreenshot() { controller.takeScreenshot() }
    @objc private func showControls() { controller.setToolbarCollapsed(false) }
    @objc private func undoDrawing() { controller.undoDrawing() }
    @objc private func redoDrawing() { controller.redoDrawing() }
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(undoDrawing): return controller.canUndoDrawing
        case #selector(redoDrawing): return controller.canRedoDrawing
        case #selector(showControls): return controller.session.mode != .off
        default: return true
        }
    }
    @objc private func settings() { controller.showSettings() }
    @objc private func updates() { controller.checkForUpdates() }
    @objc private func about() {
        controller.setMode(.off)
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: NSAttributedString(string: "Native macOS spotlight and annotation\nhttps://github.com/Hazyzh/cursor-highlight")])
    }
    @objc private func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        controller.stop()
        if let smokeDomain { UserDefaults.standard.removePersistentDomain(forName: smokeDomain) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Integration check against real AppKit windows. Does not change login items or user preferences.
    private func runSmokeTest() {
        do {
            controller.beginShortcutRecording(.toggle)
            try KeyboardShortcutSmokeTest.run()
            controller.cancelShortcutRecording()
            let args = ProcessInfo.processInfo.arguments
            let directory = args.firstIndex(of: "--snapshot-directory").flatMap { index in
                args.indices.contains(index + 1) ? URL(fileURLWithPath: args[index + 1], isDirectory: true) : nil
            }
            ScreenshotWindowTarget.runSmokeTest()
            try ScreenshotView.runSmokeTest(directory: directory)
        } catch { preconditionFailure("Screenshot smoke test failed: \(error)") }
        // A populated trail must actually be visible, not merely contain valid points.
        let trailPreview = CursorTrailRenderer()
        var visibleTrail = CursorTrail()
        for step in 0..<5 {
            visibleTrail.update(position: Point(x: 50 + Double(step) * 12, y: 100), at: Double(step) * 0.016)
        }
        trailPreview.update(at: Point(x: 98, y: 100), display: CGRect(x: 0, y: 0, width: 200, height: 200),
                            samples: visibleTrail.samples, time: 0.064)
        precondition(trailPreview.visibleTrailSegmentCount >= 2, "The cursor trail is too faint to see during normal movement")
        visibleTrail.update(position: Point(x: 98, y: 100), at: 0.5)
        trailPreview.update(at: Point(x: 98, y: 100), display: CGRect(x: 0, y: 0, width: 200, height: 200),
                            samples: visibleTrail.samples, time: 0.5)
        precondition(trailPreview.visibleTrailSegmentCount == 0)
        precondition(trailPreview.layer.sublayers?.allSatisfy(\.isHidden) == true,
                     "The stationary cursor must have no remaining marker or glow")
        controller.setMode(.spotlight)
        precondition(controller.panels.count == NSScreen.screens.count && !controller.panels.isEmpty)
        precondition(controller.panels.allSatisfy(\.ignoresMouseEvents))
        let overlayViews = controller.panels.compactMap { $0.contentView as? OverlayView }
        func checkCursorEffect() {
            for view in overlayViews {
                let visible = view.displayFrame.contains(controller.cursor.cgPoint)
                    && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                precondition(view.cursorEffectLayer.isHidden == !visible)
                precondition(view.cursorEffectLayer.sublayers?.allSatisfy {
                    $0 is CAShapeLayer && $0.contents == nil && ($0.animationKeys()?.isEmpty ?? true)
                } == true, "Only trail strokes may remain; no light, image or diffusion animation")
                if visible { precondition(view.bounds.contains(view.cursorTrailRenderer.headPosition)) }
            }
        }
        controller.preferences.cursorEffect = .none
        precondition(overlayViews.allSatisfy { $0.cursorEffectLayer.isHidden })
        controller.preferences.cursorEffect = .trail
        checkCursorEffect()
        controller.setMode(.annotate)
        precondition(controller.panels.allSatisfy { !$0.ignoresMouseEvents })
        precondition(overlayViews.allSatisfy { $0.cursorEffectLayer.isHidden })
        let screen = NSScreen.screens[0].frame
        let origin = Point(x: screen.midX - 100, y: screen.midY - 40)
        controller.beginDrawing(at: origin)
        controller.dragDrawing(to: origin + Point(x: 100, y: 80))
        controller.finishDrawing(at: origin + Point(x: 100, y: 80))
        precondition(controller.session.document.shapes.count == 1)
        let drawingID = controller.session.document.shapes[0].id
        controller.undoDrawing()
        precondition(controller.session.document.shapes.isEmpty && controller.session.document.canRedo)
        controller.redoDrawing()
        precondition(controller.session.document.shapes.first?.id == drawingID)
        controller.setToolbarCollapsed(true)
        precondition(controller.toolbar?.isVisible == false && controller.compactToolbar?.isVisible == true)
        precondition(controller.compactToolbar?.frame.width == 44)
        let compact = controller.compactToolbar!
        func pointer(_ type: NSEvent.EventType, at point: NSPoint) {
            let event = NSEvent.mouseEvent(with: type, location: compact.convertPoint(fromScreen: point),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: compact.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 0)!
            compact.sendEvent(event)
        }
        func dragCompact(to origin: NSPoint) {
            let start = NSPoint(x: compact.frame.midX, y: compact.frame.midY)
            let end = NSPoint(x: origin.x + 22, y: origin.y + 22)
            pointer(.leftMouseDown, at: start)
            pointer(.leftMouseDragged, at: end)
            pointer(.leftMouseUp, at: end)
        }
        let farEdge = NSScreen.screens.map(\.frame.maxX).max()! + 500
        dragCompact(to: NSPoint(x: farEdge, y: compact.frame.minY))
        precondition(NSScreen.screens.contains { $0.visibleFrame.contains(compact.frame) })
        let visible = compact.screen!.visibleFrame
        let savedOrigin = NSPoint(x: floor(visible.minX + (visible.width - 44) * 0.3),
                                  y: floor(visible.minY + (visible.height - 44) * 0.6))
        dragCompact(to: savedOrigin)
        precondition(Point(compact.frame.origin).distance(to: Point(savedOrigin)) < 1,
                     "Drag ended at \(compact.frame.origin), expected \(savedOrigin)")
        precondition(controller.preferences.compactToolbarPosition != nil && controller.preferences.toolbarCollapsed)
        precondition(controller.toolbar?.isVisible == false)
        // A click with slight pointer jitter expands, without recording a move.
        let click = NSPoint(x: compact.frame.midX, y: compact.frame.midY)
        pointer(.leftMouseDown, at: click)
        pointer(.leftMouseUp, at: NSPoint(x: click.x + 1, y: click.y + 1))
        precondition(controller.toolbar?.isVisible == true && controller.compactToolbar?.isVisible == false)
        precondition(controller.session.mode == .annotate && controller.session.document.shapes.first?.id == drawingID)
        controller.setMode(.spotlight)
        precondition(controller.session.document.shapes.count == 1)
        controller.setMode(.annotate)
        controller.setMode(.off)
        controller.toggle()
        precondition(controller.session.mode == .annotate)
        if let smokeDomain {
            let reloaded = AppController(defaults: UserDefaults(suiteName: smokeDomain)!)
            precondition(reloaded.preferences.lastMode == .annotate)
            reloaded.setToolbarCollapsed(true)
            reloaded.toggle()
            precondition(Point(reloaded.compactToolbar!.frame.origin).distance(to: Point(savedOrigin)) < 1)
            reloaded.setMode(.off)
            // A disconnected display falls back to an available screen.
            reloaded.preferences.compactToolbarPosition?.displayID = UInt32.max
            reloaded.toggle()
            precondition(NSScreen.screens.contains { $0.visibleFrame.contains(reloaded.compactToolbar!.frame) })
            reloaded.stop()
        }
        // Recreate an annotation for the owned-view rendering evidence after the new session.
        controller.beginDrawing(at: origin)
        controller.finishDrawing(at: origin + Point(x: 100, y: 80))
        // Show the arrow silhouette without selection handles in rendering evidence.
        controller.setMode(.spotlight)
        controller.setMode(.annotate)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [self] in
            Task { @MainActor in
                let args = ProcessInfo.processInfo.arguments
                if let flag = args.firstIndex(of: "--snapshot-directory"), args.indices.contains(flag + 1) {
                    do { try await controller.writeSmokeSnapshots(to: URL(fileURLWithPath: args[flag + 1], isDirectory: true)) }
                    catch { preconditionFailure("Snapshot failed: \(error)") }
                }
                controller.setMode(.off)
                precondition(controller.panels.isEmpty && controller.session.document.shapes.isEmpty)
                let directory = args.firstIndex(of: "--snapshot-directory").flatMap { index in
                    args.indices.contains(index + 1) ? URL(fileURLWithPath: args[index + 1], isDirectory: true) : nil
                }
                do { try await ScreenshotController.runFeedbackSmokeTest(directory: directory) }
                catch { preconditionFailure("Screenshot feedback smoke test failed: \(error)") }
                print("Native smoke test passed: displays, input modes, drawing, rendering, session cleanup.")
                NSApp.terminate(nil)
            }
        }
    }
}
