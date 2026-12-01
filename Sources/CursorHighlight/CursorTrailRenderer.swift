import AppKit
import HighlightCore
import QuartzCore

/// A fading trail beside the unchanged native cursor, with no stationary light or animation.
@MainActor
final class CursorTrailRenderer {
    let layer = CALayer()
    private(set) var headPosition = CGPoint.zero
    private let segments: [CAShapeLayer] = (0..<23).map { _ in CAShapeLayer() }
    private let trailGlow: [CAShapeLayer] = (0..<23).map { _ in CAShapeLayer() }
    var visibleTrailSegmentCount: Int { segments.filter { !$0.isHidden && $0.opacity >= 0.3 }.count }

    init() {
        layer.name = "Cursor trail"
        for segment in trailGlow + segments {
            segment.fillColor = NSColor.clear.cgColor
            segment.lineCap = .round
            segment.contentsScale = 2
            layer.addSublayer(segment)
        }
    }

    private func position(for point: Point, display: CGRect) -> CGPoint {
        // Preserve the existing trail alignment next to the native click hotspot.
        let x = point.x - display.minX, y = point.y - display.minY
        let offsetX: CGFloat = x + 4 > display.width - 7 ? -4 : 4
        let offsetY: CGFloat = y - 1 < 7 ? 7 : -1
        return CGPoint(x: min(max(7, x + offsetX), max(7, display.width - 7)),
                       y: min(max(7, y + offsetY), max(7, display.height - 7)))
    }

    func update(at point: Point, display: CGRect, samples: [CursorTrail.Sample], time: Double) {
        headPosition = position(for: point, display: display)
        let offset = CGPoint(x: headPosition.x - (point.x - display.minX),
                             y: headPosition.y - (point.y - display.minY))
        func trailPosition(_ sample: Point) -> CGPoint {
            CGPoint(x: sample.x - display.minX + offset.x, y: sample.y - display.minY + offset.y)
        }
        for (index, segment) in segments.enumerated() {
            let glow = trailGlow[index]
            guard index + 1 < samples.count else { segment.isHidden = true; glow.isHidden = true; continue }
            let a = samples[index], b = samples[index + 1]
            let freshness = max(0, min(1, 1 - (time - b.time) / CursorTrail.lifetime))
            let progress = Double(index + 1) / Double(samples.count - 1)
            let strength = freshness * (0.25 + 0.75 * progress)
            let path = CGMutablePath()
            path.move(to: trailPosition(a.position))
            path.addLine(to: trailPosition(b.position))
            segment.path = path
            segment.strokeColor = NSColor(calibratedRed: 0.25 + progress * 0.35, green: 0.65 + progress * 0.2, blue: 1, alpha: 1).cgColor
            segment.lineWidth = 0.7 + strength * 2.5
            segment.opacity = Float(strength * 0.68)
            segment.isHidden = false
            glow.path = path
            glow.strokeColor = NSColor(calibratedRed: 0.15, green: 0.6, blue: 1, alpha: 1).cgColor
            glow.lineWidth = segment.lineWidth + 4
            glow.opacity = Float(strength * 0.13)
            glow.isHidden = false
        }
    }
}
