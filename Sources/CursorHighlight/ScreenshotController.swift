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
    var onSuspend: (() -> Void)?
    var onFinish: (() -> Void)?
    var canUndo: Bool { activeView?.canUndoAnnotation ?? false }
    var canRedo: Bool { activeView?.canRedoAnnotation ?? false }
    func undo() { activeView?.undoAnnotation(nil) }
    func redo() { activeView?.redoAnnotation(nil) }

    func start(frameEnabled: Bool = false) {
        guard !isActive else { return }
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
                show(captures, windowTargets: windowTargets, frameEnabled: frameEnabled)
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

    private func show(_ captures: [(NSScreen, CGImage)], windowTargets: [ScreenshotWindowTarget], frameEnabled: Bool) {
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
                                      frameEnabled: frameEnabled, windowTargets: windowTargets.compactMap { $0.clipped(to: screen.frame) })
            view.onActivate = { [weak self, weak view] in
                guard let self, let view else { return }
                if let activeView, activeView !== view { activeView.reset() }
                activeView = view
            }
            view.onCancel = { [weak self] in self?.finish() }
            view.onCopy = { [weak self] in self?.finish() }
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

    func finish(restoreFocus: Bool = true) {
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
}
