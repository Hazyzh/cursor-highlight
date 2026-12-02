import AppKit

/// Shared sample workspace and typography for documentation animations.
@MainActor
enum DemoCanvas {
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

