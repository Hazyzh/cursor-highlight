import AppKit

/// Optional export presentation. The selected screenshot remains at its original pixel density.
@MainActor
enum ScreenshotFrameRenderer {
    static func render(_ source: NSBitmapImageRep, scale: CGFloat) -> NSBitmapImageRep? {
        guard let image = source.cgImage, scale.isFinite, scale > 0 else { return nil }
        let margin = ceil(5 * scale), border = ceil(1.5 * scale)
        let padding = margin + border
        let width = source.pixelsWide + Int(padding * 2)
        let height = source.pixelsHigh + Int(padding * 2)
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
            let context = NSGraphicsContext(bitmapImageRep: bitmap)?.cgContext else { return nil }
        let canvas = CGRect(x: 0, y: 0, width: width, height: height)
        let card = canvas.insetBy(dx: margin, dy: margin)
        let content = CGRect(x: padding, y: padding, width: CGFloat(source.pixelsWide), height: CGFloat(source.pixelsHigh))
        let radius = min(8 * scale, min(content.width, content.height) / 8)
        let cardPath = CGPath(roundedRect: card, cornerWidth: radius + border, cornerHeight: radius + border, transform: nil)

        context.setFillColor(NSColor.white.cgColor)
        context.fill(canvas)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -scale), blur: 2 * scale,
                          color: NSColor.black.withAlphaComponent(0.14).cgColor)
        context.addPath(cardPath)
        context.fillPath()
        context.restoreGState()
        context.setStrokeColor(NSColor.black.withAlphaComponent(0.055).cgColor)
        context.setLineWidth(max(0.5, 0.5 * scale))
        context.addPath(cardPath)
        context.strokePath()
        context.saveGState()
        context.addPath(CGPath(roundedRect: content, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.clip()
        context.interpolationQuality = .none
        context.draw(image, in: content)
        context.restoreGState()
        return bitmap
    }

    private static let sample: NSBitmapImageRep = {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 480, pixelsHigh: 280,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
        let colors = [NSColor(calibratedRed: 0.22, green: 0.36, blue: 0.75, alpha: 1).cgColor,
                      NSColor(calibratedRed: 0.40, green: 0.69, blue: 0.81, alpha: 1).cgColor]
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])!
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 480, y: 280), options: [])
        context.setFillColor(NSColor.white.withAlphaComponent(0.95).cgColor)
        context.addPath(CGPath(roundedRect: CGRect(x: 48, y: 40, width: 384, height: 200), cornerWidth: 12, cornerHeight: 12, transform: nil))
        context.fillPath()
        for (index, width) in [190, 286, 244].enumerated() {
            context.setFillColor(NSColor(calibratedWhite: index == 0 ? 0.34 : 0.83, alpha: 1).cgColor)
            context.addPath(CGPath(roundedRect: CGRect(x: 80, y: 188 - index * 44, width: width, height: index == 0 ? 16 : 12), cornerWidth: 6, cornerHeight: 6, transform: nil))
            context.fillPath()
        }
        return bitmap
    }()
    private static let plainPreview = NSImage(cgImage: sample.cgImage!, size: .zero)
    private static let framedPreview = NSImage(cgImage: render(sample, scale: 2)!.cgImage!, size: .zero)

    static func preview(enabled: Bool) -> NSImage { enabled ? framedPreview : plainPreview }
}
