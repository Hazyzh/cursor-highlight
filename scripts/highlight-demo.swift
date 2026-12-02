import AppKit
import QuartzCore
import SwiftUI

/// Documentation-only rendering: no global hotkeys, tracking, screen access or live preferences.
@main
@MainActor
struct HighlightDemo {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.appearance = NSAppearance(named: .aqua)
        let domain = "com.hazyzh.CursorHighlight.demo.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let controller = AppController(defaults: defaults)
        defer { controller.stop() }
        try controller.writeHighlightDemo(to: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
    }
}

private extension OverlayView {
    func prepareDemoFrame(at time: Double) {
        updateSpotlight()
        ringLayer.removeAnimation(forKey: "rotation")
        ringLayer.setAffineTransform(CGAffineTransform(rotationAngle: time * .pi / 3))
    }
}

private extension AppController {
    func writeHighlightDemo(to directory: URL) throws {
        // Set only isolated model state: setMode/start would create real display overlays and hotkeys.
        session.setMode(.spotlight)
        preferences.opacity = 0.62
        preferences.radius = 95
        preferences.cursorEffect = .none
        let scene = DemoCanvas.sample()
        let display = NSRect(x: 0, y: 0, width: 960, height: 600)
        let overlay = OverlayView(frame: display, displayFrame: display, controller: self)
        let controls = NSHostingView(rootView: ToolbarView(controller: self))
        controls.frame = NSRect(x: 0, y: 0, width: 480, height: 100)
        let panel = OverlayPanel(contentRect: display, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = overlay
        defer { panel.close() }
        overlay.layoutSubtreeIfNeeded()
        var index = 0
        var point = NSPoint(x: 400, y: 420)
        var previous = point
        var history: [(Point, Double)] = []
        var active = false
        var phase = "1 / FOCUS YOUR AUDIENCE"
        var caption = "Option + X · A clear spotlight follows your cursor."
        var trailVisible = false
        func frame() throws {
            let time = Double(index) / 12
            let now = ProcessInfo.processInfo.systemUptime
            for step in 1...6 {
                let fraction = Double(step) / 6
                let position = Point(x: previous.x + (point.x - previous.x) * fraction,
                                     y: previous.y + (point.y - previous.y) * fraction)
                history.append((position, time - 1.0 / 12 + fraction / 12))
            }
            history.removeAll { time - $0.1 >= CursorTrail.lifetime }
            var trail = CursorTrail()
            for (position, sampleTime) in history { trail.update(position: position, at: now - (time - sampleTime)) }
            cursor = Point(point)
            cursorTrail = trailVisible ? trail : CursorTrail()
            overlay.prepareDemoFrame(at: time)
            overlay.layer?.sublayers?.forEach { $0.displayIfNeeded() }
            controls.layoutSubtreeIfNeeded()
            let toolbar = controls.bitmapImageRepForCachingDisplay(in: controls.bounds)!
            controls.cacheDisplay(in: controls.bounds, to: toolbar)
            let output = DemoCanvas.bitmap(DemoCanvas.size) { context in
                context.draw(scene, in: display)
                if active {
                    overlay.layer?.render(in: context)
                    DemoCanvas.card(NSRect(x: 240, y: 20, width: 480, height: 105), color: NSColor.white.withAlphaComponent(0.97))
                    context.draw(toolbar.cgImage!, in: NSRect(x: 240, y: 22, width: 480, height: 100))
                }
                let arrow = NSCursor.arrow
                let size = NSSize(width: arrow.image.size.width * 1.5, height: arrow.image.size.height * 1.5)
                arrow.image.draw(in: NSRect(x: point.x - arrow.hotSpot.x * 1.5,
                    y: point.y - size.height + arrow.hotSpot.y * 1.5, width: size.width, height: size.height))
                NSColor.white.setFill(); NSRect(x: 0, y: 600, width: 960, height: 100).fill()
                DemoCanvas.text("Cursor Highlight", 28, 661, size: 12, weight: .semibold, color: .secondaryLabelColor)
                DemoCanvas.text(phase, 28, 630, size: 23, weight: .bold)
                DemoCanvas.text(caption, 28, 608, size: 14, color: .secondaryLabelColor)
            }
            try output.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(String(format: "frame-%04d.png", index)))
            previous = point
            index += 1
        }
        func hold(_ count: Int) throws { for _ in 0..<count { try frame() } }
        func move(_ end: NSPoint, count: Int) throws {
            let start = point
            for step in 1...count {
                let t = Double(step) / Double(count)
                let eased = t * t * (3 - 2 * t)
                point = NSPoint(x: start.x + (end.x - start.x) * eased, y: start.y + (end.y - start.y) * eased)
                try frame()
            }
        }
        try hold(6)
        active = true
        try hold(10)
        try move(NSPoint(x: 575, y: 378), count: 22)
        try hold(6)
        try move(NSPoint(x: 490, y: 330), count: 20)
        try hold(6)
        phase = "2 / ADJUST THE SPOTLIGHT"
        caption = "Option + scroll · Make room for a detail or the whole idea."
        for _ in 0..<12 { adjustRadius(delta: 2, precise: true); try frame() }
        try hold(8)
        for _ in 0..<14 { adjustRadius(delta: -2, precise: true); try frame() }
        try hold(8)
        phase = "3 / FOLLOW EVERY MOVEMENT"
        caption = "Optional fading cursor trail · Motion stays easy to follow."
        preferences.cursorEffect = .trail
        trailVisible = true
        try move(NSPoint(x: 705, y: 440), count: 15)
        try move(NSPoint(x: 350, y: 350), count: 18)
        try move(NSPoint(x: 710, y: 226), count: 18)
        try hold(12)
        precondition(overlay.cursorTrailRenderer.visibleTrailSegmentCount == 0, "The trail must disappear when the cursor stops")
        phase = "READY FOR YOUR NEXT PRESENTATION"
        caption = "Esc ends the session · Keep your menu bar app ready."
        active = false
        try hold(18)
        try String(index).write(to: directory.appendingPathComponent("frame-count.txt"), atomically: true, encoding: .utf8)
        print("Rendered \(index) native spotlight frames with isolated preferences and no screen capture.")
    }
}
