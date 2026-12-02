import AppKit

/// Documentation-only animation driven through the real screenshot editor with fictional content.
@main
@MainActor
struct ScreenshotDemo {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.appearance = NSAppearance(named: .aqua)
        let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try ScreenshotView.writeDemo(to: destination)
    }
}

@MainActor
private enum DemoCanvas {
    static let size = NSSize(width: 960, height: 700)
    static func bitmap(_ size: NSSize, draw: (CGContext) -> Void) -> NSBitmapImageRep {
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let graphics = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.current = graphics
        draw(graphics.cgContext)
        NSGraphicsContext.restoreGraphicsState()
        return image
    }
    static func text(_ string: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat = 16,
                     weight: NSFont.Weight = .regular, color: NSColor = .labelColor) {
        (string as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
    }
    static func card(_ rect: NSRect, color: NSColor, radius: CGFloat = 10) {
        color.setFill(); NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }
    static func sample() -> CGImage {
        bitmap(NSSize(width: 960, height: 600)) { context in
            NSColor(srgbRed: 0.88, green: 0.92, blue: 0.97, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: 960, height: 600).fill()
            card(NSRect(x: 65, y: 240, width: 650, height: 300), color: NSColor(white: 0.96, alpha: 1))
            text("Workspace", 90, 504, size: 16, weight: .semibold, color: .secondaryLabelColor)
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: -5), blur: 20, color: NSColor.black.withAlphaComponent(0.15).cgColor)
            card(NSRect(x: 150, y: 160, width: 660, height: 390), color: .white)
            context.restoreGState()
            card(NSRect(x: 150, y: 508, width: 660, height: 42), color: NSColor(white: 0.96, alpha: 1))
            NSColor(white: 0.96, alpha: 1).setFill(); NSRect(x: 150, y: 508, width: 660, height: 20).fill()
            for (offset, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
                color.setFill(); NSBezierPath(ovalIn: NSRect(x: 167 + offset * 20, y: 523, width: 11, height: 11)).fill()
            }
            text("Project Notes", 420, 519, size: 15, weight: .medium, color: .secondaryLabelColor)
            NSColor(white: 0.97, alpha: 1).setFill(); NSRect(x: 150, y: 170, width: 140, height: 338).fill()
            text("WORKSPACE", 168, 468, size: 10, weight: .bold, color: .secondaryLabelColor)
            card(NSRect(x: 161, y: 419, width: 116, height: 32), color: NSColor.systemBlue.withAlphaComponent(0.10), radius: 6)
            text("Launch notes", 173, 427, size: 13, weight: .medium, color: .systemBlue)
            text("Ideas", 173, 386, size: 13, color: .secondaryLabelColor)
            text("Archive", 173, 345, size: 13, color: .secondaryLabelColor)
            text("Release checklist", 318, 458, size: 25, weight: .bold)
            text("A small plan. Ready to share.", 318, 431, size: 14, color: .secondaryLabelColor)
            card(NSRect(x: 711, y: 459, width: 67, height: 24), color: NSColor.systemGreen.withAlphaComponent(0.11), radius: 12)
            text("READY", 723, 465, size: 10, weight: .bold, color: .systemGreen)
            let rows = [("Window selection", "Choose the right window in one click."),
                        ("Screenshot editor", "Highlight what matters with annotations."),
                        ("Share with the team", "Copy the result into any conversation.")]
            for (index, row) in rows.enumerated() {
                let y = CGFloat(366 - index * 54)
                NSColor(white: 0.91, alpha: 1).setFill(); NSRect(x: 318, y: y - 12, width: 457, height: 1).fill()
                card(NSRect(x: 320, y: y + 4, width: 17, height: 17), color: NSColor.systemBlue.withAlphaComponent(0.12), radius: 4)
                text("✓", 322, y + 4, size: 12, weight: .semibold, color: .systemBlue)
                text(row.0, 349, y + 8, size: 16, weight: .semibold)
                text(row.1, 349, y - 9, size: 12, color: .secondaryLabelColor)
            }
            card(NSRect(x: 316, y: 207, width: 461, height: 39), color: NSColor(white: 0.96, alpha: 1), radius: 6)
            text("Contact", 329, 220, size: 12, color: .secondaryLabelColor)
            text("demo@example.com", 407, 219, size: 14, weight: .medium)
            text("SAMPLE CONTENT", 168, 183, size: 9, weight: .semibold, color: .tertiaryLabelColor)
        }.cgImage!
    }
}

private extension ScreenshotView {
    static func writeDemo(to directory: URL) throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let view = ScreenshotView(frame: NSRect(x: 0, y: 0, width: 960, height: 600), image: DemoCanvas.sample(),
                                  pasteboard: pasteboard, frameEnabled: true,
                                  windowTargets: [ScreenshotWindowTarget(id: 1, frame: NSRect(x: 150, y: 160, width: 660, height: 390)),
                                                  ScreenshotWindowTarget(id: 2, frame: NSRect(x: 65, y: 240, width: 650, height: 300))])
        let panel = OverlayPanel(contentRect: view.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false; panel.contentView = view
        defer { panel.close() }
        var frameIndex = 0
        var cursor = NSPoint(x: 100, y: 460)
        var phase = "1 / SELECT A WINDOW"
        var caption = "Control + Command + A · Hover, then click. Or drag any region."
        var result: NSBitmapImageRep?
        func pointer(_ type: NSEvent.EventType, _ point: NSPoint, clicks: Int = 1) {
            cursor = point
            let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, eventNumber: frameIndex, clickCount: clicks, pressure: 1)!
            switch type {
            case .leftMouseDown: view.mouseDown(with: event)
            case .leftMouseDragged: view.mouseDragged(with: event)
            case .leftMouseUp: view.mouseUp(with: event)
            default: view.mouseMoved(with: event)
            }
        }
        func frame(click: Bool = false) throws {
            view.layoutSubtreeIfNeeded()
            let screen = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: screen)
            let output = DemoCanvas.bitmap(DemoCanvas.size) { context in
                NSColor(srgbRed: 0.96, green: 0.97, blue: 0.99, alpha: 1).setFill()
                NSRect(origin: .zero, size: DemoCanvas.size).fill()
                if let result {
                    let width = CGFloat(result.pixelsWide), height = CGFloat(result.pixelsHigh)
                    context.draw(result.cgImage!, in: NSRect(x: (960 - width) / 2, y: 100, width: width, height: height))
                    DemoCanvas.text("Copied to clipboard", 378, 63, size: 20, weight: .semibold, color: .systemGreen)
                } else {
                    context.draw(screen.cgImage!, in: view.bounds)
                    let arrow = NSCursor.arrow.image
                    let scale: CGFloat = 1.5
                    let size = NSSize(width: arrow.size.width * scale, height: arrow.size.height * scale)
                    arrow.draw(in: NSRect(x: cursor.x - NSCursor.arrow.hotSpot.x * scale,
                        y: cursor.y - size.height + NSCursor.arrow.hotSpot.y * scale, width: size.width, height: size.height))
                    if click {
                        NSColor.systemBlue.withAlphaComponent(0.5).setStroke()
                        let ring = NSBezierPath(ovalIn: NSRect(x: cursor.x - 12, y: cursor.y - 12, width: 24, height: 24))
                        ring.lineWidth = 2; ring.stroke()
                    }
                }
                NSColor.white.setFill(); NSRect(x: 0, y: 600, width: 960, height: 100).fill()
                DemoCanvas.text("Cursor Highlight", 28, 661, size: 12, weight: .semibold, color: .secondaryLabelColor)
                DemoCanvas.text(phase, 28, 630, size: 23, weight: .bold)
                DemoCanvas.text(caption, 28, 608, size: 14, color: .secondaryLabelColor)
            }
            let name = String(format: "frame-%04d.png", frameIndex)
            try output.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(name))
            frameIndex += 1
        }
        func hold(_ count: Int) throws { for _ in 0..<count { try frame() } }
        func move(_ end: NSPoint, count: Int = 8) throws {
            let start = cursor
            for index in 1...count {
                let t = CGFloat(index) / CGFloat(count)
                let eased = t * t * (3 - 2 * t)
                pointer(.mouseMoved, NSPoint(x: start.x + (end.x - start.x) * eased, y: start.y + (end.y - start.y) * eased))
                try frame()
            }
        }
        func choose(_ tool: Tool) throws {
            let button = view.toolButtons[tool]!
            try move(view.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), from: button), count: 5)
            button.performClick(nil)
            try frame(click: true)
        }
        func draw(_ tool: Tool, from start: NSPoint, to end: NSPoint) throws {
            try choose(tool); try move(start, count: 5)
            pointer(.leftMouseDown, start)
            for index in 1...10 {
                let t = CGFloat(index) / 10
                pointer(.leftMouseDragged, NSPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t))
                try frame()
            }
            pointer(.leftMouseUp, end); try hold(4)
        }
        pointer(.mouseMoved, cursor); try hold(6)
        try move(NSPoint(x: 480, y: 450), count: 15); try hold(8)
        pointer(.leftMouseDown, cursor); pointer(.leftMouseUp, cursor); try frame(click: true); try hold(8)
        phase = "2 / ANNOTATE WHAT MATTERS"
        caption = "Arrows, rectangles, mosaic and text · Keep the important details clear."
        try draw(.rectangle, from: NSPoint(x: 312, y: 298), to: NSPoint(x: 778, y: 350))
        try draw(.arrow, from: NSPoint(x: 637, y: 266), to: NSPoint(x: 692, y: 323))
        try draw(.mosaic, from: NSPoint(x: 403, y: 213), to: NSPoint(x: 635, y: 238))
        try choose(.text); try move(NSPoint(x: 420, y: 431), count: 5)
        pointer(.leftMouseDown, cursor); pointer(.leftMouseUp, cursor)
        for count in 1..."Ready to share".count {
            view.textEditor!.string = String("Ready to share".prefix(count))
            view.textDidChange(Notification(name: NSText.didChangeNotification)); try frame()
        }
        view.commitText(); try choose(.select); try hold(8)
        phase = "3 / COPY AND SHARE"
        caption = "Copy, press Enter or double-click · Optional rounded white frame."
        func copyButton(in node: NSView) -> NSButton? {
            if let button = node as? NSButton, button.title == "Copy ↵" { return button }
            return node.subviews.compactMap { copyButton(in: $0) }.first
        }
        let copy = copyButton(in: view.toolbar)!
        try move(view.convert(NSPoint(x: copy.bounds.midX, y: copy.bounds.midY), from: copy), count: 10)
        copy.performClick(nil)
        precondition(pasteboard.data(forType: .png) != nil && view.document.shapes.count == 4)
        result = view.renderedCapture()!
        try hold(24)
        try String(frameIndex).write(to: directory.appendingPathComponent("frame-count.txt"), atomically: true, encoding: .utf8)
        print("Rendered \(frameIndex) native editor frames using sample content and an isolated clipboard.")
    }
}
