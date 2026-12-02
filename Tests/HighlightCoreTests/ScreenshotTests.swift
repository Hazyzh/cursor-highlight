import Foundation
import Testing
@testable import HighlightCore

struct ScreenshotTests {
    @Test func screenshotDefaultsAreEnabledAndOptOutSurvivesReload() throws {
        let fresh = Preferences.load(from: nil)
        #expect(fresh.screenshotFrameEnabled && fresh.screenshotSoundEnabled)
        let legacy = Preferences.load(from: Data(#"{"radius":177,"toolbarCollapsed":true}"#.utf8))
        #expect(legacy.screenshotFrameEnabled && legacy.screenshotSoundEnabled && legacy.radius == 177 && legacy.toolbarCollapsed)
        var preferences = legacy
        preferences.screenshotFrameEnabled = false
        preferences.screenshotSoundEnabled = false
        preferences.shortcuts.screenshot = GlobalKeyboardShortcut(keyCode: 1, modifiers: [.control, .command])
        #expect(Preferences.load(from: try JSONEncoder().encode(preferences)) == preferences)
    }

    @Test func malformedScreenshotOptionsKeepOtherPreferences() {
        let loaded = Preferences.load(from: Data(#"{"radius":177,"screenshotFrameEnabled":"bad","screenshotSoundEnabled":"bad","color":"yellow"}"#.utf8))
        #expect(loaded.screenshotFrameEnabled && loaded.screenshotSoundEnabled && loaded.radius == 177 && loaded.color == .yellow)
    }

    @Test func shiftConstrainsEllipseInEveryDragDirectionAndCanBeReleased() {
        for endpoint in [Point(x: 180, y: 140), Point(x: 20, y: 140), Point(x: 180, y: 60), Point(x: 20, y: 60)] {
            var document = DrawingDocument()
            document.begin(at: Point(x: 100, y: 100), tool: .ellipse, color: .red, lineWidth: 4)
            document.drag(to: endpoint)
            #expect(document.selection?.bounds.width == 80 && document.selection?.bounds.height == 40)
            document.drag(to: endpoint, constrainEllipse: true)
            #expect(document.selection?.bounds.width == 80 && document.selection?.bounds.height == 80)
            document.drag(to: endpoint, constrainEllipse: false)
            #expect(document.selection?.bounds.height == 40)
            document.finish(at: endpoint, constrainEllipse: true)
            #expect(document.shapes[0].bounds.width == document.shapes[0].bounds.height)
            document.undo()
            #expect(document.shapes.isEmpty)
        }
    }

    @Test func shiftCircleRemainsRoundAtSelectionEdges() {
        var document = DrawingDocument()
        let bounds = Bounds(.zero, Point(x: 200, y: 150))
        document.begin(at: Point(x: 170, y: 100), tool: .ellipse, color: .red, lineWidth: 4)
        document.finish(at: Point(x: 190, y: 150), constrainEllipse: true, within: bounds)
        #expect(document.shapes[0].bounds == Bounds(Point(x: 170, y: 100), Point(x: 200, y: 130)))
    }

    @Test func mosaicRegionsCanMoveResizeAndUndo() throws {
        var document = DrawingDocument()
        document.begin(at: Point(x: 20, y: 30), kind: .mosaic, color: .red, lineWidth: 8)
        document.finish(at: Point(x: 100, y: 90))
        let original = document.shapes[0]
        #expect(original.kind == .mosaic && original.hitTest(Point(x: 60, y: 60)))
        document.begin(at: Point(x: 60, y: 60), kind: .mosaic, color: .red, lineWidth: 8)
        document.finish(at: Point(x: 70, y: 70))
        #expect(document.shapes[0].bounds.min == Point(x: 30, y: 40))
        document.undo()
        #expect(document.shapes == [original])
        document.begin(at: original.bounds.max, kind: .mosaic, color: .red, lineWidth: 8)
        document.finish(at: Point(x: 140, y: 110))
        #expect(document.shapes[0].bounds.max == Point(x: 140, y: 110))
        document.undo()
        document.undo()
        #expect(document.shapes.isEmpty)
        document.redo()
        #expect(document.shapes == [original])
        #expect(try JSONDecoder().decode(DrawingShape.self, from: JSONEncoder().encode(original)) == original)
    }

    @Test func reverseDragAndRetinaCropUseOppositeYAxes() {
        var selection = ScreenshotSelection(width: 800, height: 600)
        selection.begin(at: Point(x: 500.2, y: 450.2))
        selection.finish(at: Point(x: 100.1, y: 200.1))
        #expect(selection.region == Bounds(Point(x: 100.1, y: 200.1), Point(x: 500.2, y: 450.2)))
        #expect(selection.pixelCrop(imageWidth: 1600, imageHeight: 1200) == Bounds(Point(x: 200, y: 299), Point(x: 1001, y: 800)))
    }

    @Test func selectionStaysWithinDisplayWhenMoved() {
        var selection = ScreenshotSelection(width: 800, height: 600)
        selection.begin(at: Point(x: 100, y: 100))
        selection.finish(at: Point(x: 400, y: 300))
        selection.begin(at: Point(x: 200, y: 200))
        selection.finish(at: Point(x: 2000, y: -500))
        #expect(selection.region == Bounds(Point(x: 500, y: 0), Point(x: 800, y: 200)))
    }

    @Test func resizingAcrossOppositeCornerNormalizesBounds() {
        var selection = ScreenshotSelection(width: 800, height: 600)
        selection.begin(at: Point(x: 100, y: 100))
        selection.finish(at: Point(x: 400, y: 300))
        selection.begin(at: Point(x: 100, y: 100))
        selection.finish(at: Point(x: 500, y: 400))
        #expect(selection.region == Bounds(Point(x: 400, y: 300), Point(x: 500, y: 400)))
    }

    @Test func emptyAndTinySelectionsCannotExport() {
        var selection = ScreenshotSelection(width: 800, height: 600)
        #expect(selection.pixelCrop(imageWidth: 1600, imageHeight: 1200) == nil)
        selection.begin(at: Point(x: 10, y: 10))
        selection.finish(at: Point(x: 11, y: 400))
        #expect(selection.region == nil)
        selection.begin(at: Point(x: -30, y: -30))
        selection.finish(at: Point(x: 900, y: 700))
        #expect(selection.pixelCrop(imageWidth: 1600, imageHeight: 1200) == Bounds(.zero, Point(x: 1600, y: 1200)))
        #expect(selection.pixelCrop(imageWidth: 0, imageHeight: 1200) == nil)
    }

    @Test func textMovesAndParticipatesInHistoryAndSerialization() throws {
        let text = DrawingShape(kind: .text, points: [Point(x: 20, y: 30), Point(x: 180, y: 80)],
                                color: .yellow, text: "截图标注\nHello", fontSize: 26)
        var document = DrawingDocument()
        document.insert(text)
        #expect(document.shapes.count == 1)
        document.begin(at: Point(x: 40, y: 50), tool: .arrow, color: .red, lineWidth: 4)
        document.finish(at: Point(x: 70, y: 80))
        #expect(document.shapes[0].bounds.min == Point(x: 50, y: 60))
        document.undo()
        #expect(document.shapes == [text])
        document.undo()
        #expect(document.shapes.isEmpty)
        document.redo()
        #expect(document.shapes == [text])
        #expect(try JSONDecoder().decode(DrawingShape.self, from: JSONEncoder().encode(text)) == text)
    }

    @Test func oldShapesStillDecodeAndBlankTextIsRejected() throws {
        let old = """
        {"id":"12345678-1234-1234-1234-123456789012","kind":"rectangle","points":[{"x":0,"y":0},{"x":100,"y":100}],"color":"red","lineWidth":4}
        """
        let shape = try JSONDecoder().decode(DrawingShape.self, from: Data(old.utf8))
        #expect(shape.text == nil && shape.fontSize == nil && shape.isVisible)
        var document = DrawingDocument()
        document.insert(DrawingShape(kind: .text, points: [.zero, Point(x: 100, y: 40)], text: " \n "))
        #expect(document.shapes.isEmpty && !document.canUndo)
    }
}
