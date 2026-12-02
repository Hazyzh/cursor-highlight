import Foundation

public enum BrushTool: String, CaseIterable, Codable, Sendable {
    case arrow, pen, ellipse, rectangle
}

public enum BrushColor: String, CaseIterable, Codable, Sendable {
    case red, yellow, gray
}

public enum ShapeKind: String, Codable, Sendable {
    case arrow, pen, ellipse, rectangle, image, text, mosaic
}

public struct DrawingShape: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var kind: ShapeKind
    public var points: [Point]
    public var color: BrushColor
    public var lineWidth: Double
    public var imageData: Data?
    public var text: String?
    public var fontSize: Double?

    public init(id: UUID = UUID(), kind: ShapeKind, points: [Point], color: BrushColor = .red,
                lineWidth: Double = 4, imageData: Data? = nil, text: String? = nil, fontSize: Double? = nil) {
        self.id = id; self.kind = kind; self.points = points
        self.color = color; self.lineWidth = lineWidth; self.imageData = imageData
        self.text = text; self.fontSize = fontSize
    }

    public var bounds: Bounds {
        guard let first = points.first else { return Bounds(.zero, .zero) }
        return Bounds(
            Point(x: points.map(\.x).min() ?? first.x, y: points.map(\.y).min() ?? first.y),
            Point(x: points.map(\.x).max() ?? first.x, y: points.map(\.y).max() ?? first.y)
        )
    }

    public var handles: [Point] {
        guard kind != .pen && kind != .text else { return [] }
        if kind == .arrow { return points.count >= 2 ? [points[0], points[points.count - 1]] : [] }
        let b = bounds
        return [b.min, Point(x: b.center.x, y: b.min.y), Point(x: b.max.x, y: b.min.y),
                Point(x: b.min.x, y: b.center.y), Point(x: b.max.x, y: b.center.y),
                Point(x: b.min.x, y: b.max.y), Point(x: b.center.x, y: b.max.y), b.max]
    }

    public var arrowVertices: [Point] {
        guard points.count >= 2 else { return [] }
        let a = points[0], b = points[points.count - 1], length = a.distance(to: b)
        guard length > 0 else { return [] }
        let dx = (b.x - a.x) / length, dy = (b.y - a.y) / length
        let headLength = Swift.min(length * 0.4, Swift.max(22, lineWidth * 3.5, Swift.min(36, length * 0.14)))
        let halfHead = Swift.min(length * 0.24, Swift.max(12, lineWidth * 2.2, Swift.min(18, length * 0.07)))
        let halfNeck = Swift.min(halfHead * 0.5, Swift.max(4, lineWidth * 0.8))
        func p(_ x: Double, _ y: Double) -> Point {
            Point(x: a.x + dx * x - dy * y, y: a.y + dy * x + dx * y)
        }
        // The shaft widens continuously from a fine tail to the broad arrowhead.
        return [a, p(length - headLength, -halfNeck),
                p(length - headLength, -halfHead), b, p(length - headLength, halfHead),
                p(length - headLength, halfNeck)]
    }

    public func hitTest(_ p: Point, tolerance: Double = 5) -> Bool {
        let threshold = tolerance + lineWidth / 2
        switch kind {
        case .pen:
            return Geometry.isNearPolyline(p, points: points, tolerance: threshold)
        case .image, .text, .mosaic:
            return bounds.contains(p)
        case .arrow:
            let vertices = arrowVertices
            return Geometry.isInsidePolygon(p, vertices: vertices)
                || Geometry.isNearPolyline(p, points: vertices + vertices.prefix(1), tolerance: tolerance)
        case .rectangle:
            let b = bounds
            let corners = [b.min, Point(x: b.max.x, y: b.min.y), b.max, Point(x: b.min.x, y: b.max.y), b.min]
            return Geometry.isNearPolyline(p, points: corners, tolerance: threshold)
        case .ellipse:
            let b = bounds
            guard b.width > 0, b.height > 0 else {
                return Geometry.isNearPolyline(p, points: [b.min, b.max], tolerance: threshold)
            }
            let vertices = (0...128).map { step -> Point in
                let angle = Double(step) * 2 * .pi / 128
                return Point(x: b.center.x + cos(angle) * b.width / 2,
                             y: b.center.y + sin(angle) * b.height / 2)
            }
            return Geometry.isNearPolyline(p, points: vertices, tolerance: threshold)
        }
    }

    public func translated(by offset: Point) -> DrawingShape {
        var result = self
        result.points = points.map { $0 + offset }
        return result
    }

    public func resized(handle: Int, to point: Point) -> DrawingShape {
        guard handles.indices.contains(handle) else { return self }
        var result = self
        if kind == .arrow {
            result.points[handle == 0 ? 0 : points.count - 1] = point
        } else {
            var a = bounds.min, b = bounds.max
            if [0, 3, 5].contains(handle) { a.x = point.x }
            if [2, 4, 7].contains(handle) { b.x = point.x }
            if [0, 1, 2].contains(handle) { a.y = point.y }
            if [5, 6, 7].contains(handle) { b.y = point.y }
            result.points = [a, b]
        }
        return result
    }

    public var isVisible: Bool {
        if kind == .text { return !(text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) && bounds.width > 0 && bounds.height > 0 }
        if kind == .pen { return points.count > 1 && zip(points, points.dropFirst()).contains { $0 != $1 } }
        if kind == .arrow { return (points.first?.distance(to: points.last ?? .zero) ?? 0) > 2 }
        return bounds.width > 2 && bounds.height > 2
    }
}
