import Foundation

/// A screenshot uses display-local points, with an upward y axis, independent of backing scale.
public struct ScreenshotSelection: Sendable {
    public let canvas: Bounds
    public private(set) var region: Bounds?
    private var gesture: Gesture?

    private enum Gesture: Sendable {
        case create(Point)
        case move(Bounds, Point)
        case resize(Bounds, Int)
    }

    public init(width: Double, height: Double) {
        canvas = Bounds(.zero, Point(x: width, y: height))
    }

    public var handles: [Point] {
        guard let region else { return [] }
        return DrawingShape(kind: .rectangle, points: [region.min, region.max]).handles
    }

    public mutating func begin(at point: Point) {
        let p = clamped(point)
        if let region, let handle = handles.firstIndex(where: { $0.distance(to: p) <= 8 }) {
            gesture = .resize(region, handle)
        } else if let region, region.contains(p) {
            gesture = .move(region, p)
        } else {
            region = Bounds(p, p)
            gesture = .create(p)
        }
    }

    public mutating func drag(to point: Point) {
        let p = clamped(point)
        switch gesture {
        case .create(let start): region = Bounds(start, p)
        case .move(let original, let start):
            let offset = p - start
            let dx = max(-original.min.x, min(canvas.max.x - original.max.x, offset.x))
            let dy = max(-original.min.y, min(canvas.max.y - original.max.y, offset.y))
            region = Bounds(original.min + Point(x: dx, y: dy), original.max + Point(x: dx, y: dy))
        case .resize(let original, let handle):
            region = DrawingShape(kind: .rectangle, points: [original.min, original.max]).resized(handle: handle, to: p).bounds
        case nil: break
        }
    }

    public mutating func finish(at point: Point) {
        drag(to: point)
        gesture = nil
        if let region, region.width < 3 || region.height < 3 { self.region = nil }
    }

    /// Raster crop coordinates have a downward y axis. Round outward to retain edge pixels.
    public func pixelCrop(imageWidth: Int, imageHeight: Int) -> Bounds? {
        guard let region, region.width >= 3, region.height >= 3,
              canvas.width > 0, canvas.height > 0, imageWidth > 0, imageHeight > 0 else { return nil }
        let sx = Double(imageWidth) / canvas.width, sy = Double(imageHeight) / canvas.height
        return Bounds(Point(x: floor(region.min.x * sx), y: floor((canvas.height - region.max.y) * sy)),
                      Point(x: ceil(region.max.x * sx), y: ceil((canvas.height - region.min.y) * sy)))
    }

    private func clamped(_ p: Point) -> Point {
        Point(x: max(0, min(canvas.max.x, p.x)), y: max(0, min(canvas.max.y, p.y)))
    }
}
