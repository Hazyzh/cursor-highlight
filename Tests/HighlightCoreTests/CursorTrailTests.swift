import Testing
import Foundation
@testable import HighlightCore

struct CursorTrailTests {
    @Test func trailFadesAfterStoppingInsteadOfAccumulatingAtRest() {
        var trail = CursorTrail()
        trail.update(position: .zero, at: 0)
        trail.update(position: Point(x: 20, y: 10), at: 0.04)
        trail.update(position: Point(x: 40, y: 20), at: 0.08)
        #expect(trail.samples.count == 3)
        trail.update(position: Point(x: 40, y: 20), at: 0.32)
        #expect(trail.samples.count == 2)
        trail.update(position: Point(x: 40, y: 20), at: 0.6)
        #expect(trail.samples.isEmpty)
        trail.update(position: Point(x: 40, y: 20), at: 0.61)
        #expect(trail.samples.isEmpty)
    }

    @Test func trailDoesNotBridgeCursorWarpsAndKeepsMemoryBounded() {
        var trail = CursorTrail()
        for i in 0..<100 { trail.update(position: Point(x: Double(i) * 3, y: 0), at: Double(i) * 0.001) }
        #expect(trail.samples.count <= 24 && trail.samples.count > 1)
        let length = zip(trail.samples, trail.samples.dropFirst()).reduce(0.0) { $0 + $1.0.position.distance(to: $1.1.position) }
        #expect(length <= CursorTrail.maximumLength + 0.0001)
        trail.update(position: Point(x: -2000, y: 500), at: 0.11)
        #expect(trail.samples.count == 1)
        trail.reset()
        #expect(trail.samples.isEmpty)
    }

    @Test func fastMotionLeavesOnlyAShortTailAndStillExpires() {
        var trail = CursorTrail()
        trail.update(position: .zero, at: 0)
        trail.update(position: Point(x: 120, y: 0), at: 0.01)
        #expect(trail.samples.count == 2)
        #expect(trail.samples.first?.position == Point(x: 20, y: 0))
        #expect(trail.samples.last?.position == Point(x: 120, y: 0))
        trail.update(position: Point(x: 120, y: 0), at: 0.4)
        #expect(trail.samples.isEmpty)
    }

    @Test func legacyLightSettingsMigrateToTrail() {
        let glow = Preferences.load(from: Data(#"{"cursorEffect":"glow","radius":150}"#.utf8))
        let pulse = Preferences.load(from: Data(#"{"cursorEffect":"pulse","radius":180}"#.utf8))
        #expect(glow.cursorEffect == .trail && glow.radius == 150)
        #expect(pulse.cursorEffect == .trail && pulse.radius == 180)
        let color = Preferences.load(from: Data(#"{"cursorEffect":"color"}"#.utf8))
        #expect(color.cursorEffect == .trail)
        let beacon = Preferences.load(from: Data(#"{"cursorEffect":"beacon","radius":125}"#.utf8))
        #expect(beacon.cursorEffect == .trail && beacon.radius == 125)
    }
}
