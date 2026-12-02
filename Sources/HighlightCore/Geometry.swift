import Foundation

public struct Point: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) { self.x = x; self.y = y }
    public static let zero = Point(x: 0, y: 0)
    public func distance(to other: Point) -> Double { hypot(x - other.x, y - other.y) }
    public static func + (lhs: Point, rhs: Point) -> Point { Point(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
    public static func - (lhs: Point, rhs: Point) -> Point { Point(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
}

public struct Bounds: Equatable, Sendable {
    public var min: Point
    public var max: Point
    public var width: Double { max.x - min.x }
    public var height: Double { max.y - min.y }
    public var center: Point { Point(x: (min.x + max.x) / 2, y: (min.y + max.y) / 2) }

    public init(_ a: Point, _ b: Point) {
        min = Point(x: Swift.min(a.x, b.x), y: Swift.min(a.y, b.y))
        max = Point(x: Swift.max(a.x, b.x), y: Swift.max(a.y, b.y))
    }

    public func contains(_ point: Point, margin: Double = 0) -> Bool {
        point.x >= min.x - margin && point.x <= max.x + margin
            && point.y >= min.y - margin && point.y <= max.y + margin
    }

    public func localPoint(fromDesktop point: Point) -> Point { point - min }
}

public enum Geometry {
    /// Keep the original drag corner fixed; fit the square in the selected region in every quadrant.
    public static func squareEndpoint(from start: Point, to end: Point, within bounds: Bounds? = nil) -> Point {
        let dx = end.x - start.x, dy = end.y - start.y
        let sx: Double = dx < 0 ? -1 : 1, sy: Double = dy < 0 ? -1 : 1
        var side = max(abs(dx), abs(dy))
        if let bounds {
            side = max(0, min(side, sx > 0 ? bounds.max.x - start.x : start.x - bounds.min.x,
                                   sy > 0 ? bounds.max.y - start.y : start.y - bounds.min.y))
        }
        return start + Point(x: sx * side, y: sy * side)
    }

    public static func distance(_ p: Point, toSegmentFrom a: Point, to b: Point) -> Double {
        let d = b - a
        let lengthSquared = d.x * d.x + d.y * d.y
        guard lengthSquared > 0 else { return p.distance(to: a) }
        let t = Swift.max(0, Swift.min(1, ((p.x - a.x) * d.x + (p.y - a.y) * d.y) / lengthSquared))
        return p.distance(to: Point(x: a.x + t * d.x, y: a.y + t * d.y))
    }

    public static func isNearPolyline(_ point: Point, points: [Point], tolerance: Double) -> Bool {
        guard let first = points.first else { return false }
        if points.count == 1 { return point.distance(to: first) <= tolerance }
        return zip(points, points.dropFirst()).contains {
            distance(point, toSegmentFrom: $0.0, to: $0.1) <= tolerance
        }
    }

    public static func isInsidePolygon(_ p: Point, vertices: [Point]) -> Bool {
        guard vertices.count >= 3 else { return false }
        var inside = false
        var previous = vertices.last!
        for vertex in vertices {
            if (vertex.y > p.y) != (previous.y > p.y) {
                let crossing = (previous.x - vertex.x) * (p.y - vertex.y) / (previous.y - vertex.y) + vertex.x
                if p.x < crossing { inside.toggle() }
            }
            previous = vertex
        }
        return inside
    }
}
