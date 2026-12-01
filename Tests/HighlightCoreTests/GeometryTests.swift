import Testing
import Foundation
@testable import HighlightCore

struct GeometryTests {
    @Test func testSegmentDistanceClampsToEndpointsAndHandlesZeroLength() {
        #expect(Geometry.distance(Point(x: 20, y: 0), toSegmentFrom: .zero, to: Point(x: 10, y: 0)) == 10)
        #expect(Geometry.distance(Point(x: 3, y: 4), toSegmentFrom: .zero, to: .zero) == 5)
        #expect(Geometry.distance(Point(x: 5, y: 4), toSegmentFrom: .zero, to: Point(x: 10, y: 0)) == 4)
    }

    @Test func testDisplayLocalCoordinatesSupportNegativeOrigins() {
        let display = Bounds(Point(x: -1920, y: -200), Point(x: 0, y: 880))
        #expect(display.localPoint(fromDesktop: Point(x: -1800, y: -100)) == Point(x: 120, y: 100))
        #expect(display.contains(Point(x: -1800, y: -100)))
        #expect(!(display.contains(Point(x: 10, y: 10))))
    }

    @Test func testReverseRectangleDragHasNormalizedBoundsAndBorderHit() {
        let shape = DrawingShape(kind: .rectangle, points: [Point(x: 100, y: 80), .zero])
        #expect(shape.bounds.width == 100)
        #expect(shape.hitTest(Point(x: 50, y: 0)))
        #expect(!(shape.hitTest(Point(x: 50, y: 40))))
        #expect(!(shape.hitTest(Point(x: 140, y: 0))))
    }

    @Test func testEllipseHitTestsOutlineRatherThanBoundingBox() {
        let shape = DrawingShape(kind: .ellipse, points: [.zero, Point(x: 200, y: 100)])
        #expect(shape.hitTest(Point(x: 200, y: 50)))
        #expect(shape.hitTest(Point(x: 100, y: 0)))
        #expect(!(shape.hitTest(Point(x: 100, y: 50))))
        #expect(!(shape.hitTest(.zero)))
    }

    @Test func testArrowHitTestTracksRotatedFilledHead() {
        let shape = DrawingShape(kind: .arrow, points: [Point(x: -100, y: -100), Point(x: -100, y: 0)])
        #expect(shape.hitTest(Point(x: -100, y: -40)))
        #expect(shape.hitTest(Point(x: -95, y: -12)))
        #expect(!(shape.hitTest(Point(x: -50, y: -40))))
    }

    @Test func testArrowWidensFromFineTailToProminentHead() {
        let shape = DrawingShape(kind: .arrow, points: [.zero, Point(x: 200, y: 0)])
        #expect(!shape.hitTest(Point(x: 20, y: 0.8), tolerance: 0))
        #expect(shape.hitTest(Point(x: 80, y: 0.8), tolerance: 0))
        #expect(!shape.hitTest(Point(x: 80, y: 2.5), tolerance: 0))
        #expect(shape.hitTest(Point(x: 150, y: 2.5), tolerance: 0))
        #expect(shape.hitTest(Point(x: 180, y: 8), tolerance: 0))
        #expect(!shape.hitTest(Point(x: 20, y: 8), tolerance: 0))
        // The fine tail remains selectable with the normal pointer tolerance.
        #expect(shape.hitTest(Point(x: 10, y: 3)))
    }

    @Test func testShortAndRotatedTaperedArrowsStayWithinTheirEndpoints() {
        for length in [3.0, 12, 40, 200] {
            for width in [4.0, 8, 12] {
                let start = Point(x: -50, y: 100)
                let direction = Point(x: -0.8, y: 0.6)
                let end = start + Point(x: direction.x * length, y: direction.y * length)
                let shape = DrawingShape(kind: .arrow, points: [start, end], lineWidth: width)
                #expect(shape.arrowVertices.allSatisfy { vertex in
                    let offset = vertex - start
                    let projection = offset.x * direction.x + offset.y * direction.y
                    return vertex.x.isFinite && vertex.y.isFinite && projection >= -0.0001 && projection <= length + 0.0001
                })
                let middle = start + Point(x: direction.x * length * 0.5, y: direction.y * length * 0.5)
                #expect(shape.hitTest(middle, tolerance: 0))
            }
        }
        #expect(DrawingShape(kind: .arrow, points: [.zero, .zero]).arrowVertices.isEmpty)
    }

    @Test func testArrowThicknessStillChangesHeadAndShaftWeight() {
        let thin = DrawingShape(kind: .arrow, points: [.zero, Point(x: 160, y: 0)], lineWidth: 4)
        let thick = DrawingShape(kind: .arrow, points: thin.points, lineWidth: 12)
        #expect(!thin.hitTest(Point(x: 90, y: 4), tolerance: 0))
        #expect(thick.hitTest(Point(x: 90, y: 4), tolerance: 0))
        #expect(!thin.hitTest(Point(x: 125, y: 15), tolerance: 0))
        #expect(thick.hitTest(Point(x: 125, y: 15), tolerance: 0))
    }

    @Test func testResizeKeepsOppositeCornerFixedAcrossCrossing() {
        let shape = DrawingShape(kind: .rectangle, points: [.zero, Point(x: 100, y: 100)])
        let resized = shape.resized(handle: 0, to: Point(x: 150, y: 120))
        #expect(resized.bounds.min == Point(x: 100, y: 100))
        #expect(resized.bounds.max == Point(x: 150, y: 120))
        #expect(shape.bounds.min == .zero)
    }

    @Test func testArrowEndpointResizeDoesNotMoveOtherEndpoint() {
        let shape = DrawingShape(kind: .arrow, points: [.zero, Point(x: 100, y: 100)])
        #expect(shape.resized(handle: 1, to: Point(x: 200, y: 50)).points == [.zero, Point(x: 200, y: 50)])
    }

    @Test func testPlainShapeDataRoundTripsWithoutRenderingObjects() throws {
        let shape = DrawingShape(kind: .image, points: [.zero, Point(x: 20, y: 30)], imageData: Data([1, 2, 3]))
        #expect(try JSONDecoder().decode(DrawingShape.self, from: JSONEncoder().encode(shape)) == shape)
    }
}
