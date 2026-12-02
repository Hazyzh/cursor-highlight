import AppKit
import HighlightCore

/// Shared by the live overlay, screenshot editor and clipboard rasterization.
@MainActor
final class AnnotationRenderer {
    private var imageCache: [UUID: NSImage] = [:]
    private let mosaicSource: CGImage?
    private let mosaicCanvasSize: NSSize
    private var mosaicCache: [Int: CGImage] = [:]

    init(mosaicSource: CGImage? = nil, canvasSize: NSSize = .zero) {
        self.mosaicSource = mosaicSource
        mosaicCanvasSize = canvasSize
    }

    func retainImages(in shapes: [DrawingShape]) {
        let ids = Set(shapes.map(\.id))
        imageCache = imageCache.filter { ids.contains($0.key) }
    }

    func render(_ shape: DrawingShape, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        context.setStrokeColor(shape.color.native.cgColor)
        context.setFillColor(shape.color.native.cgColor)
        context.setLineWidth(shape.lineWidth)
        context.setLineCap(.round); context.setLineJoin(.round)
        let b = shape.bounds
        let rect = CGRect(x: b.min.x, y: b.min.y, width: b.width, height: b.height)
        let path = CGMutablePath()
        switch shape.kind {
        case .mosaic:
            guard let mosaicSource, mosaicCanvasSize.width > 0, mosaicCanvasSize.height > 0 else { return }
            let blockSize = max(8, Int(shape.lineWidth * 2))
            if mosaicCache[blockSize] == nil {
                let width = max(1, Int(ceil(mosaicCanvasSize.width / Double(blockSize))))
                let height = max(1, Int(ceil(mosaicCanvasSize.height / Double(blockSize))))
                guard let reduced = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                reduced.interpolationQuality = .high
                reduced.draw(mosaicSource, in: CGRect(x: 0, y: 0, width: width, height: height))
                mosaicCache[blockSize] = reduced.makeImage()
            }
            if let pixels = mosaicCache[blockSize] {
                context.clip(to: rect)
                context.interpolationQuality = .none
                context.draw(pixels, in: CGRect(origin: .zero, size: mosaicCanvasSize))
            }
        case .rectangle: context.stroke(rect)
        case .ellipse: context.strokeEllipse(in: rect)
        case .pen, .arrow:
            let vertices = shape.kind == .arrow ? shape.arrowVertices : shape.points
            guard let first = vertices.first else { return }
            path.move(to: first.cgPoint)
            for vertex in vertices.dropFirst() { path.addLine(to: vertex.cgPoint) }
            if shape.kind == .arrow { path.closeSubpath() }
            context.addPath(path)
            if shape.kind == .arrow { context.fillPath() } else { context.strokePath() }
        case .text:
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: shape.fontSize ?? 22, weight: .medium),
                .foregroundColor: shape.color.native
            ]
            NSAttributedString(string: shape.text ?? "", attributes: attributes).draw(in: rect)
            NSGraphicsContext.restoreGraphicsState()
        case .image:
            if imageCache[shape.id] == nil, let data = shape.imageData { imageCache[shape.id] = NSImage(data: data) }
            if let image = imageCache[shape.id], let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                context.draw(cg, in: rect)
            }
        }
    }
}
