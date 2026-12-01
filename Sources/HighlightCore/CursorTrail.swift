import Foundation

public struct CursorTrail: Sendable {
    public struct Sample: Equatable, Sendable {
        public var position: Point
        public var time: Double
    }

    public static let lifetime = 0.30
    public static let maximumLength = 100.0
    public private(set) var samples: [Sample] = []
    private var lastPosition: Point?
    public init() {}

    public mutating func update(position: Point, at time: Double) {
        guard position.x.isFinite, position.y.isFinite, time.isFinite else { return }
        samples.removeAll { time - $0.time >= Self.lifetime || $0.time > time }
        if let lastPosition {
            let distance = lastPosition.distance(to: position)
            if distance > 180 { samples.removeAll() }
            else if distance < 2 { return }
        }
        samples.append(Sample(position: position, time: time))
        lastPosition = position
        if samples.count > 24 { samples.removeFirst(samples.count - 24) }
        var length = 0.0
        for index in stride(from: samples.count - 2, through: 0, by: -1) {
            let a = samples[index], b = samples[index + 1]
            let distance = a.position.distance(to: b.position)
            if length + distance > Self.maximumLength {
                let fraction = (Self.maximumLength - length) / distance
                let tail = Sample(position: Point(x: b.position.x + (a.position.x - b.position.x) * fraction,
                                                  y: b.position.y + (a.position.y - b.position.y) * fraction),
                                  time: b.time + (a.time - b.time) * fraction)
                samples.removeFirst(index + 1)
                if fraction > 0 { samples.insert(tail, at: 0) }
                break
            }
            length += distance
        }
    }

    public mutating func reset() { samples.removeAll(); lastPosition = nil }
}
