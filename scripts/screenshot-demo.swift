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
