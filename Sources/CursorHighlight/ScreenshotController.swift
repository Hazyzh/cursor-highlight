import AppKit
import HighlightCore
// Older SDKs omit Sendable annotations; all returned capture objects stay on the main actor.
@preconcurrency import ScreenCaptureKit

/// Owns one frozen capture. No image is persisted or copied before explicit completion.
@MainActor
final class ScreenshotController {
    private(set) var isActive = false
    private(set) var panels: [OverlayPanel] = []
    private var generation = UUID()
    private var activeView: ScreenshotView?
    private var previousApplication: NSRunningApplication?
    private let feedback: ScreenshotFeedback
    private let pasteboard: NSPasteboard?
    var onSuspend: (() -> Void)?
    var onFinish: (() -> Void)?
    var canUndo: Bool { activeView?.canUndoAnnotation ?? false }
    var canRedo: Bool { activeView?.canRedoAnnotation ?? false }
    func undo() { activeView?.undoAnnotation(nil) }
    func redo() { activeView?.redoAnnotation(nil) }

    init(feedback: ScreenshotFeedback = ScreenshotFeedback(), pasteboard: NSPasteboard? = nil) {
        self.feedback = feedback
        self.pasteboard = pasteboard
    }

    func start(frameEnabled: Bool = false, soundEnabled: Bool = false) {
        guard !isActive else { return }
        feedback.dismiss()
        let invokingApplication = NSWorkspace.shared.frontmostApplication
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            let alert = NSAlert()
            alert.messageText = "Screen Recording Permission Required"
            alert.informativeText = "Allow Cursor Highlight in System Settings → Privacy & Security → Screen Recording, then try again. macOS may require you to reopen the app. Highlight and annotation do not need this permission."
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
            } else {
                invokingApplication?.activate(options: [])
            }
            return
        }
        isActive = true
        generation = UUID()
        let token = generation
        previousApplication = invokingApplication
        onSuspend?()
        Task {
            do {
                // Let ordered-out windows leave the compositor before taking the frozen images.
                try await Task.sleep(nanoseconds: 160_000_000)
                guard isActive, generation == token else { return }
                let screens = NSScreen.screens
                let content: SCShareableContent?
                if #available(macOS 14.0, *) { content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) }
                else { content = nil }
                let windowTargets = ScreenshotWindowTarget.capture()
                var captures: [(NSScreen, CGImage)] = []
                for screen in screens {
                    guard let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else { continue }
                    let image: CGImage
                    if #available(macOS 14.0, *), let display = content?.displays.first(where: { $0.displayID == id }) {
                        let filter = SCContentFilter(display: display, excludingWindows: [])
                        let config = SCStreamConfiguration()
                        config.width = Int(screen.frame.width * screen.backingScaleFactor)
                        config.height = Int(screen.frame.height * screen.backingScaleFactor)
                        config.showsCursor = false
                        image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                    } else {
                        guard let captured = CGDisplayCreateImage(id) else { throw CaptureError.unavailable }
                        image = captured
                    }
                    captures.append((screen, image))
                }
                guard isActive, generation == token else { return }
                guard !captures.isEmpty else { throw CaptureError.unavailable }
                show(captures, windowTargets: windowTargets, frameEnabled: frameEnabled, soundEnabled: soundEnabled)
            } catch {
                guard isActive, generation == token else { return }
                finish()
                let alert = NSAlert()
                alert.messageText = "Could Not Take Screenshot"
                alert.informativeText = "Check Screen Recording permission and try again. \(error.localizedDescription)"
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            }
        }
    }

    private func show(_ captures: [(NSScreen, CGImage)], windowTargets: [ScreenshotWindowTarget], frameEnabled: Bool,
                      soundEnabled: Bool) {
        for (screen, image) in captures {
            let panel = OverlayPanel(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false, screen: screen)
            panel.setFrame(screen.frame, display: false)
            panel.title = "Screenshot"
            panel.isReleasedWhenClosed = false
            panel.level = .screenSaver
            panel.isOpaque = true
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.acceptsMouseMovedEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            let view = ScreenshotView(frame: NSRect(origin: .zero, size: screen.frame.size), image: image,
                                      pasteboard: pasteboard, frameEnabled: frameEnabled,
                                      windowTargets: windowTargets.compactMap { $0.clipped(to: screen.frame) })
            view.onActivate = { [weak self, weak view] in
                guard let self, let view else { return }
                if let activeView, activeView !== view { activeView.reset() }
                activeView = view
            }
            view.onCancel = { [weak self] in self?.finish() }
            view.onCopy = { [weak self, weak view] image in
                guard let self, self.isActive, let region = view?.selection.region else { return }
                let rect = NSRect(x: screen.frame.minX + region.min.x, y: screen.frame.minY + region.min.y,
                                  width: region.width, height: region.height)
                self.finish()
                self.feedback.show(on: screen, region: rect, image: image, soundEnabled: soundEnabled)
            }
            panel.contentView = view
            panels.append(panel)
        }
        NSApp.activate(ignoringOtherApps: true)
        for panel in panels { panel.orderFrontRegardless() }
        let key = panels.first { $0.frame.contains(NSEvent.mouseLocation) } ?? panels.first
        key?.makeKeyAndOrderFront(nil)
        key?.makeFirstResponder(key?.contentView)
        for panel in panels { (panel.contentView as? ScreenshotView)?.refreshWindowHover() }
    }

    func finish(restoreFocus: Bool = true, dismissFeedback: Bool = true) {
        if dismissFeedback { feedback.dismiss() }
        guard isActive else { return }
        isActive = false
        generation = UUID()
        panels.forEach { $0.close() }
        panels.removeAll()
        activeView = nil
        onFinish?()
        if restoreFocus, NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            previousApplication?.activate(options: [])
        }
        previousApplication = nil
    }

    private enum CaptureError: LocalizedError {
        case unavailable
        var errorDescription: String? { "The display image is unavailable." }
    }

    /// Exercises actual completion and cancellation with generated pixels and an isolated clipboard.
    static func runFeedbackSmokeTest(directory: URL?) async throws {
        var soundCount = 0
        let feedback = ScreenshotFeedback(playShutter: { soundCount += 1 })
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let controller = ScreenshotController(feedback: feedback, pasteboard: pasteboard)
        defer { controller.finish(restoreFocus: false) }
        let screen = NSScreen.screens[0]
        let context = CGContext(data: nil, width: Int(screen.frame.width), height: Int(screen.frame.height),
                                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(NSColor.systemBlue.cgColor)
        context.fill(CGRect(origin: .zero, size: screen.frame.size))
        context.setFillColor(NSColor.systemRed.cgColor)
        context.fill(CGRect(x: 105, y: 160, width: 270, height: 170))
        context.setFillColor(NSColor.systemGreen.cgColor)
        context.fill(CGRect(x: 105, y: 310, width: 270, height: 30))
        let image = context.makeImage()!
        func begin(soundEnabled: Bool, frameEnabled: Bool = false) -> ScreenshotView {
            feedback.dismiss()
            controller.isActive = true
            controller.show([(screen, image)], windowTargets: [], frameEnabled: frameEnabled, soundEnabled: soundEnabled)
            return controller.panels[0].contentView as! ScreenshotView
        }
        func copy(_ view: ScreenshotView) {
            for (type, point) in [(NSEvent.EventType.leftMouseDown, NSPoint(x: 80, y: 140)),
                                  (.leftMouseDragged, NSPoint(x: 400, y: 350)),
                                  (.leftMouseUp, NSPoint(x: 400, y: 350))] {
                let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: view.window!.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
                if type == .leftMouseDown { view.mouseDown(with: event) }
                else if type == .leftMouseDragged { view.mouseDragged(with: event) }
                else { view.mouseUp(with: event) }
            }
            view.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: view.window!.windowNumber,
                context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!)
        }
        pasteboard.setString("cancel sentinel", forType: .string)
        _ = begin(soundEnabled: true)
        controller.finish(restoreFocus: false)
        precondition(feedback.panels.isEmpty && soundCount == 0 && pasteboard.string(forType: .string) == "cancel sentinel")
        copy(begin(soundEnabled: false))
        precondition(!controller.isActive && !feedback.panels.isEmpty && soundCount == 0)
        precondition(pasteboard.data(forType: .png) != nil && pasteboard.data(forType: .tiff) != nil)
        precondition(feedback.panels.allSatisfy { $0.ignoresMouseEvents && !$0.canBecomeKey && !$0.canBecomeMain })
        precondition(screen.visibleFrame.contains(feedback.panels[0].frame), "The preview must fit the capture display")
        for display in [NSRect(x: -1440, y: 0, width: 1440, height: 900),
                        NSRect(x: 0, y: 900, width: 1440, height: 900),
                        NSRect(x: 0, y: 0, width: 240, height: 200)] {
            for size in [NSSize(width: 5000, height: 80), NSSize(width: 80, height: 5000), NSSize(width: 320, height: 210)] {
                let layout = ScreenshotFeedback.layout(imageSize: size, visibleFrame: display)
                precondition(display.contains(layout.card) && CGRect(origin: .zero, size: layout.card.size).contains(layout.preview))
            }
        }
        controller.finish(restoreFocus: false, dismissFeedback: false)
        precondition(!feedback.panels.isEmpty, "Restoring the previous app's focus must not hide success feedback")
        for _ in 0..<80 {
            if feedback.panels.count == 1 && feedback.panels[0].alphaValue == 1 { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        precondition(feedback.panels.count == 1 && feedback.panels[0].alphaValue == 1,
                     "The collected image must become a visible success card")
        let preview = feedback.panels[0].contentView!.subviews[0] as! NSImageView
        let previewImage = preview.image!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        let pixels = NSBitmapImageRep(cgImage: previewImage)
        let center = pixels.colorAt(x: pixels.pixelsWide / 2, y: pixels.pixelsHigh / 2)!.usingColorSpace(.deviceRGB)!
        let top = pixels.colorAt(x: pixels.pixelsWide / 2, y: pixels.pixelsHigh / 10)!.usingColorSpace(.deviceRGB)!
        precondition(center.redComponent > center.blueComponent, "The card must preview the copied pixels")
        precondition(top.greenComponent > top.redComponent, "The preview must preserve the exported image's orientation")
        precondition(abs(preview.image!.size.width / preview.image!.size.height - 320.0 / 210) < 0.001,
                     "Screenshot previews must preserve their aspect ratio")
        if let directory, let view = feedback.panels.first?.contentView {
            view.layoutSubtreeIfNeeded()
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent("screenshot-copied.png"))
        }
        controller.finish(restoreFocus: false)
        precondition(feedback.panels.isEmpty, "Lifecycle cleanup must also work after the editor has closed")
        copy(begin(soundEnabled: true, frameEnabled: true))
        precondition(soundCount == 1 && !feedback.panels.isEmpty)
        let framed = NSBitmapImageRep(data: pasteboard.data(forType: .png)!)!
        precondition(framed.pixelsWide > 320 && framed.pixelsHigh > 210)
        try await Task.sleep(nanoseconds: 100_000_000)
        feedback.show(on: screen, region: NSRect(x: screen.frame.minX + 80, y: screen.frame.minY + 140, width: 320, height: 210),
                      image: framed.cgImage!, soundEnabled: false, reduceMotion: true)
        precondition(feedback.panels.count == 1 && feedback.panels[0].alphaValue == 1 && soundCount == 1,
                     "Reduce Motion must show the same preview without a collection animation")
        let framedPreview = (feedback.panels[0].contentView!.subviews[0] as! NSImageView).image!
        precondition(abs(framedPreview.size.width / framedPreview.size.height
                        - Double(framed.pixelsWide) / Double(framed.pixelsHigh)) < 0.001,
                     "The thumbnail must include the actual optional exported frame")
        try await Task.sleep(nanoseconds: 300_000_000)
        precondition(feedback.panels.count == 1, "An old dismissal must not close newer feedback")
        try await Task.sleep(nanoseconds: 1_900_000_000)
        precondition(feedback.panels.isEmpty, "Feedback must dismiss automatically")
        let soundURL = Bundle.main.url(forResource: "ScreenshotShutter", withExtension: "wav")!
        let sound = NSSound(contentsOf: soundURL, byReference: false)!
        precondition(sound.duration > 0 && sound.duration <= 0.3)
        print("Screenshot feedback smoke test passed: copied-image thumbnail, framing/aspect ratio, display placement, collection animation, optional sound, Reduce Motion, cancellation and timed cleanup.")
    }
}
