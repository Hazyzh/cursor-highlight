import Foundation
import Testing
@testable import HighlightCore

struct UndoTests {
    private func rectangle(_ offset: Double = 0) -> DrawingShape {
        DrawingShape(kind: .rectangle, points: [Point(x: offset, y: 0), Point(x: offset + 100, y: 100)])
    }

    @Test func penGestureIsOneUndoStepDespiteManyDragEvents() {
        var document = DrawingDocument()
        document.begin(at: .zero, tool: .pen, color: .red, lineWidth: 4)
        for index in 1...100 { document.drag(to: Point(x: Double(index), y: 20)) }
        document.finish()
        let completed = document.shapes
        #expect(completed.count == 1 && completed[0].points.count > 100)
        document.undo()
        #expect(document.shapes.isEmpty && !document.canUndo && document.canRedo)
        document.redo()
        #expect(document.shapes == completed && !document.canRedo)
    }

    @Test func movingAndResizingUndoAsSeparateCompleteGestures() throws {
        var document = DrawingDocument()
        let initial = rectangle()
        document.insert(initial)
        document.deselect()
        document.begin(at: Point(x: 50, y: 0), tool: .arrow, color: .red, lineWidth: 4)
        document.drag(to: Point(x: 60, y: 10))
        document.finish(at: Point(x: 80, y: 30))
        let moved = document.shapes
        #expect(moved[0].bounds.min == Point(x: 30, y: 30))
        let handle = try #require(document.selection?.handles.last)
        document.begin(at: handle, tool: .arrow, color: .red, lineWidth: 4)
        document.finish(at: Point(x: 200, y: 180))
        let resized = document.shapes
        #expect(resized[0].bounds.max == Point(x: 200, y: 180))
        document.undo()
        #expect(document.shapes == moved)
        document.undo()
        #expect(document.shapes == [initial])
        document.redo(); document.redo()
        #expect(document.shapes == resized)
    }

    @Test func clearDeleteAndImagePasteCanBeUndoneWithoutChangingLayerOrder() {
        var document = DrawingDocument()
        let image = DrawingShape(kind: .image, points: [.zero, Point(x: 200, y: 200)], imageData: Data([1, 2, 3]))
        let mark = rectangle()
        document.insert(image); document.insert(mark)
        document.clear()
        #expect(document.shapes.isEmpty)
        document.undo()
        #expect(document.shapes == [image, mark])
        document.deleteSelection()
        #expect(document.shapes == [image])
        document.undo()
        #expect(document.shapes == [image, mark])
        document.undo()
        #expect(document.shapes == [image])
        document.undo()
        #expect(document.shapes.isEmpty)
        document.redo()
        #expect(document.shapes == [image])
    }

    @Test func newDrawingAfterUndoReplacesRedoBranch() {
        var document = DrawingDocument()
        let first = rectangle(), second = rectangle(200)
        document.insert(first); document.insert(second)
        document.undo()
        #expect(document.canRedo)
        document.begin(at: Point(x: 500, y: 500), tool: .arrow, color: .yellow, lineWidth: 8)
        document.finish(at: Point(x: 600, y: 550))
        #expect(!document.canRedo && document.shapes.count == 2)
        #expect(!document.shapes.contains { $0.id == second.id })
        document.undo()
        #expect(document.shapes == [first])
    }

    @Test func emptyClicksAndSelectionDoNotConsumeHistoryOrDiscardRedo() {
        var document = DrawingDocument()
        let mark = rectangle()
        document.insert(mark); document.undo()
        document.begin(at: .zero, tool: .arrow, color: .red, lineWidth: 4)
        document.finish(at: .zero)
        #expect(!document.canUndo && document.canRedo)
        document.redo()
        document.deselect()
        document.begin(at: Point(x: 50, y: 0), tool: .pen, color: .red, lineWidth: 4)
        document.finish(at: Point(x: 50, y: 0))
        document.undo()
        #expect(document.shapes.isEmpty && !document.canUndo)
    }

    @Test func undoDuringStrokeCancelsOnlyThatStrokeAndIgnoresLaterMouseUp() {
        var document = DrawingDocument()
        let mark = rectangle()
        document.insert(mark)
        document.begin(at: Point(x: 300, y: 300), tool: .pen, color: .red, lineWidth: 4)
        document.drag(to: Point(x: 400, y: 400))
        document.undo()
        document.drag(to: Point(x: 600, y: 600))
        document.finish(at: Point(x: 600, y: 600))
        #expect(document.shapes == [mark])
        document.undo()
        #expect(document.shapes.isEmpty)
    }

    @Test func displayRelocationRebasesBothCurrentDrawingAndUndoRedoHistory() {
        var document = DrawingDocument()
        let initial = DrawingShape(kind: .rectangle, points: [Point(x: -90, y: 10), Point(x: -60, y: 40)])
        document.insert(initial); document.deselect()
        document.begin(at: Point(x: -75, y: 10), tool: .arrow, color: .red, lineWidth: 4)
        document.finish(at: Point(x: -55, y: 30))
        document.relocateDisplays([
            (from: Bounds(Point(x: -100, y: 0), Point(x: 0, y: 100)), to: Bounds(.zero, Point(x: 100, y: 100)))
        ])
        #expect(document.shapes[0].bounds.min == Point(x: 30, y: 30))
        document.undo()
        #expect(document.shapes[0].bounds.min == Point(x: 10, y: 10))
        document.redo()
        #expect(document.shapes[0].bounds.min == Point(x: 30, y: 30))
    }

    @Test func endingSessionDropsHistoryButSwitchingActiveModesPreservesIt() {
        var session = Session()
        session.setMode(.annotate)
        session.document.insert(rectangle())
        session.setMode(.spotlight)
        #expect(session.document.canUndo)
        session.setMode(.off)
        session.setMode(.annotate)
        #expect(!session.document.canUndo && !session.document.canRedo)
        session.document.undo()
        #expect(session.document.shapes.isEmpty)
    }

    @Test func historyIsBoundedForLongSessions() {
        var document = DrawingDocument()
        for index in 0..<105 { document.insert(rectangle(Double(index) * 200)) }
        for _ in 0..<100 { document.undo() }
        #expect(document.shapes.count == 5 && !document.canUndo)
        for _ in 0..<100 { document.redo() }
        #expect(document.shapes.count == 105 && !document.canRedo)
    }
}
