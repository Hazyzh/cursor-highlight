import Testing
import Foundation
@testable import HighlightCore

struct SessionTests {
    @Test func testTopmostShapeReceivesSelectionAndDraggingIsNotCumulative() {
        var document = DrawingDocument()
        let bottom = DrawingShape(kind: .rectangle, points: [.zero, Point(x: 100, y: 100)])
        let top = DrawingShape(kind: .rectangle, points: [.zero, Point(x: 100, y: 100)], color: .yellow)
        document.insert(bottom); document.insert(top); document.deselect()
        document.begin(at: Point(x: 50, y: 0), tool: .pen, color: .red, lineWidth: 4)
        #expect(document.selectedID == top.id)
        document.drag(to: Point(x: 60, y: 10))
        document.drag(to: Point(x: 70, y: 20))
        document.finish()
        #expect(document.shapes[0] == bottom)
        #expect(document.shapes[1].bounds.min == Point(x: 20, y: 20))
    }

    @Test func testOnlySelectedShapeHandlesInterceptClicks() {
        var document = DrawingDocument()
        let shape = DrawingShape(kind: .ellipse, points: [.zero, Point(x: 100, y: 100)])
        document.insert(shape); document.deselect()
        document.begin(at: .zero, tool: .arrow, color: .red, lineWidth: 4)
        document.finish(at: Point(x: -40, y: -40))
        #expect(document.shapes.count == 2)
        #expect(document.shapes[0] == shape)
    }

    @Test func testFinishingDragUsesMouseUpPosition() {
        var document = DrawingDocument()
        document.begin(at: .zero, tool: .rectangle, color: .red, lineWidth: 4)
        document.drag(to: Point(x: 50, y: 50))
        document.finish(at: Point(x: 100, y: 80))
        #expect(document.shapes.first?.bounds.max == Point(x: 100, y: 80))
    }

    @Test func testZeroSizeClickDoesNotLeaveInvisibleSelection() {
        var document = DrawingDocument()
        document.begin(at: .zero, tool: .arrow, color: .red, lineWidth: 4)
        document.finish(at: .zero)
        #expect(document.shapes.isEmpty)
        #expect(document.selectedID == nil)
    }

    @Test func testDeletingDuringEditCancelsSubsequentDrag() {
        var document = DrawingDocument()
        document.begin(at: .zero, tool: .rectangle, color: .red, lineWidth: 4)
        document.drag(to: Point(x: 100, y: 80))
        document.deleteSelection()
        document.drag(to: Point(x: 200, y: 200))
        document.finish()
        #expect(document.shapes.isEmpty)
    }

    @Test func testSwitchingActiveModesPreservesDrawingAndEndingClearsIt() {
        var session = Session()
        session.toggleAnnotation()
        session.document.insert(DrawingShape(kind: .rectangle, points: [.zero, Point(x: 100, y: 100)]))
        session.toggleAnnotation()
        #expect(session.mode == .spotlight)
        #expect(session.document.shapes.count == 1)
        #expect(session.document.selectedID == nil)
        session.toggle()
        #expect(session.mode == .off)
        #expect(session.document.shapes.isEmpty)
        session.toggle()
        #expect(session.mode == .spotlight)
        #expect(session.document.shapes.isEmpty)
    }

    @Test func testFinishingResizeCannotLeaveDegenerateShape() {
        var document = DrawingDocument()
        document.insert(DrawingShape(kind: .rectangle, points: [.zero, Point(x: 100, y: 100)]))
        document.begin(at: Point(x: 100, y: 100), tool: .arrow, color: .red, lineWidth: 4)
        document.finish(at: .zero)
        #expect(document.shapes.isEmpty)
        #expect(document.selectedID == nil)
    }

    @Test func testPenTranslationMovesEveryPoint() {
        let points = [Point.zero, Point(x: 10, y: 20), Point(x: 30, y: 10)]
        let pen = DrawingShape(kind: .pen, points: points)
        #expect(pen.translated(by: Point(x: -100, y: 40)).points == [Point(x: -100, y: 40), Point(x: -90, y: 60), Point(x: -70, y: 50)])
    }

    @Test func testDisplayRearrangementRelocatesEachShapeOnlyOnce() {
        var document = DrawingDocument()
        let left = DrawingShape(kind: .rectangle, points: [Point(x: -90, y: 10), Point(x: -60, y: 40)])
        let right = DrawingShape(kind: .image, points: [Point(x: 10, y: 10), Point(x: 40, y: 40)], imageData: Data([1]))
        document.insert(right); document.insert(left)
        let leftFrame = Bounds(Point(x: -100, y: 0), Point(x: 0, y: 100))
        let rightFrame = Bounds(.zero, Point(x: 100, y: 100))
        document.relocateDisplays([(from: leftFrame, to: rightFrame), (from: rightFrame, to: leftFrame)])
        #expect(document.shapes[0].bounds.min == Point(x: -90, y: 10))
        #expect(document.shapes[1].bounds.min == Point(x: 10, y: 10))
        #expect(document.shapes[1].id == left.id)
        #expect(document.shapes[0].imageData == right.imageData)
    }

    @Test func testPastedImageStaysBehindMarksAndDoesNotInterceptDrawing() {
        var document = DrawingDocument()
        let mark = DrawingShape(kind: .rectangle, points: [Point(x: 100, y: 100), Point(x: 140, y: 140)])
        let image = DrawingShape(kind: .image, points: [.zero, Point(x: 300, y: 300)], imageData: Data([1]))
        document.insert(mark); document.insert(image)
        #expect(document.shapes.first?.id == image.id)
        #expect(document.selectedID == nil)
        document.begin(at: Point(x: 20, y: 20), tool: .arrow, color: .red, lineWidth: 4)
        document.finish(at: Point(x: 60, y: 80))
        #expect(document.shapes.count == 3)
        #expect(document.shapes.last?.kind == .arrow)
        #expect(document.shapes.first == image)
    }

    @Test func testPreferencesNormalizeCorruptionAndOutOfRangeValues() throws {
        #expect(Preferences.load(from: Data("invalid".utf8)) == Preferences())
        var prefs = Preferences()
        prefs.radius = 999; prefs.opacity = -10; prefs.lineWidth = 27
        let loaded = Preferences.load(from: try JSONEncoder().encode(prefs))
        #expect(loaded.radius == 300)
        #expect(loaded.opacity == 0.1)
        #expect(loaded.lineWidth == 4)
        prefs.radius = .nan; prefs.opacity = .infinity
        prefs.normalize()
        #expect(prefs.radius == 100)
        #expect(prefs.opacity == 0.7)
    }

    @Test func testReleaseVersionsCompareNumericallyAndRejectInvalidTags() {
        #expect(ReleaseVersion("v1.9.0")! < ReleaseVersion("1.10.0")!)
        #expect(ReleaseVersion("v1.0.2")! < ReleaseVersion("2.0.0")!)
        #expect(ReleaseVersion("v2.0") == ReleaseVersion("2.0.0"))
        #expect(ReleaseVersion("v2.0.0-beta") == nil)
        #expect(ReleaseVersion("v2..0") == nil)
        #expect(ReleaseVersion("not-a-release") == nil)
    }

    @Test func testLegacyPreferencesKeepExistingChoicesWhenNewFieldsAreMissing() {
        let legacy = Data(#"{"radius":177,"opacity":0.45,"color":"yellow","tool":"rectangle","lineWidth":8,"animatedRing":false}"#.utf8)
        let loaded = Preferences.load(from: legacy)
        #expect(loaded.radius == 177)
        #expect(loaded.opacity == 0.45)
        #expect(loaded.color == .yellow && loaded.tool == .rectangle)
        #expect(loaded.lineWidth == 8 && !loaded.animatedRing)
        #expect(loaded.lastMode == .spotlight && !loaded.toolbarCollapsed)
    }

    @Test func testModeAndCollapsedControlsSurvivePreferenceReload() throws {
        var preferences = Preferences()
        preferences.lastMode = .annotate
        preferences.toolbarCollapsed = true
        preferences.compactToolbarPosition = CompactToolbarPosition(displayID: 42, xFraction: 0.25, yFraction: 0.75)
        preferences.radius = 180
        let reloaded = Preferences.load(from: try JSONEncoder().encode(preferences))
        #expect(reloaded == preferences)
        var session = Session()
        session.setMode(reloaded.lastMode)
        #expect(session.mode == .annotate)
    }

    @Test func testCursorEffectsSurvivePreferenceReload() throws {
        for effect in CursorEffect.allCases {
            var preferences = Preferences()
            preferences.cursorEffect = effect
            #expect(Preferences.load(from: try JSONEncoder().encode(preferences)).cursorEffect == effect)
        }
    }

    @Test func testOldOrUnknownCursorEffectKeepsOtherPreferences() {
        let legacy = Preferences.load(from: Data(#"{"radius":177,"animatedRing":false}"#.utf8))
        let future = Preferences.load(from: Data(#"{"radius":177,"cursorEffect":"future-effect"}"#.utf8))
        #expect(legacy.cursorEffect == .trail && legacy.radius == 177 && !legacy.animatedRing)
        #expect(future.cursorEffect == .trail && future.radius == 177)
    }

    @Test func testCompactPositionIsOptionalForExistingPreferences() {
        let loaded = Preferences.load(from: Data(#"{"radius":177,"toolbarCollapsed":true}"#.utf8))
        #expect(loaded.radius == 177 && loaded.toolbarCollapsed)
        #expect(loaded.compactToolbarPosition == nil)
        let malformed = Preferences.load(from: Data(#"{"radius":177,"compactToolbarPosition":{"xFraction":"bad"}}"#.utf8))
        #expect(malformed.radius == 177 && malformed.compactToolbarPosition == nil)
    }

    @Test func testCompactPositionStaysWithinVisibleScreenFractions() {
        var preferences = Preferences()
        preferences.compactToolbarPosition = CompactToolbarPosition(displayID: 42, xFraction: -0.5, yFraction: 1.5)
        preferences.normalize()
        #expect(preferences.compactToolbarPosition == CompactToolbarPosition(displayID: 42, xFraction: 0, yFraction: 1))
        preferences.compactToolbarPosition?.xFraction = .infinity
        preferences.normalize()
        #expect(preferences.compactToolbarPosition == nil)
    }

    @Test func testInactiveOrUnknownStoredModeCannotPreventStartingSession() {
        let inactive = Preferences.load(from: Data(#"{"radius":180,"lastMode":"off"}"#.utf8))
        let unknown = Preferences.load(from: Data(#"{"radius":180,"lastMode":"future-mode"}"#.utf8))
        #expect(inactive.lastMode == .spotlight && inactive.radius == 180)
        #expect(unknown.lastMode == .spotlight && unknown.radius == 180)
    }
}
