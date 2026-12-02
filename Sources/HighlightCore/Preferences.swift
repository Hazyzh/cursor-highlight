import Foundation

public enum CursorEffect: String, CaseIterable, Codable, Sendable {
    case none, trail

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        switch try value.decode(String.self) {
        case "none": self = .none
        case "trail", "pulse", "beacon", "color", "glow": self = .trail
        default: throw DecodingError.dataCorruptedError(in: value, debugDescription: "Unknown cursor effect")
        }
    }
}

public struct CompactToolbarPosition: Codable, Equatable, Sendable {
    public var displayID: UInt32
    public var xFraction: Double
    public var yFraction: Double

    public init(displayID: UInt32, xFraction: Double, yFraction: Double) {
        self.displayID = displayID
        self.xFraction = xFraction
        self.yFraction = yFraction
    }
}

public struct Preferences: Codable, Equatable, Sendable {
    public var radius: Double = 100
    public var opacity: Double = 0.7
    public var color: BrushColor = .red
    public var tool: BrushTool = .arrow
    public var lineWidth: Double = 4
    public var animatedRing = true
    public var cursorEffect: CursorEffect = .trail
    public var lastMode: SessionMode = .spotlight
    public var toolbarCollapsed = false
    public var compactToolbarPosition: CompactToolbarPosition?
    public var shortcuts = ShortcutBindings()
    public var screenshotFrameEnabled = true
    public var screenshotSoundEnabled = true

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case radius, opacity, color, tool, lineWidth, animatedRing, cursorEffect, lastMode, toolbarCollapsed, compactToolbarPosition, shortcuts, screenshotFrameEnabled, screenshotSoundEnabled
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        radius = try values.decodeIfPresent(Double.self, forKey: .radius) ?? radius
        opacity = try values.decodeIfPresent(Double.self, forKey: .opacity) ?? opacity
        color = try values.decodeIfPresent(BrushColor.self, forKey: .color) ?? color
        tool = try values.decodeIfPresent(BrushTool.self, forKey: .tool) ?? tool
        lineWidth = try values.decodeIfPresent(Double.self, forKey: .lineWidth) ?? lineWidth
        animatedRing = try values.decodeIfPresent(Bool.self, forKey: .animatedRing) ?? animatedRing
        cursorEffect = (try? values.decode(CursorEffect.self, forKey: .cursorEffect)) ?? .trail
        lastMode = (try? values.decode(SessionMode.self, forKey: .lastMode)) ?? .spotlight
        toolbarCollapsed = try values.decodeIfPresent(Bool.self, forKey: .toolbarCollapsed) ?? false
        compactToolbarPosition = try? values.decode(CompactToolbarPosition.self, forKey: .compactToolbarPosition)
        shortcuts = (try? values.decode(ShortcutBindings.self, forKey: .shortcuts)) ?? ShortcutBindings()
        screenshotFrameEnabled = (try? values.decode(Bool.self, forKey: .screenshotFrameEnabled)) ?? true
        screenshotSoundEnabled = (try? values.decode(Bool.self, forKey: .screenshotSoundEnabled)) ?? true
    }

    public mutating func normalize() {
        if !shortcuts.isValid { shortcuts = ShortcutBindings() }
        radius = radius.isFinite ? min(300, max(20, radius)) : 100
        opacity = opacity.isFinite ? min(0.9, max(0.1, opacity)) : 0.7
        lineWidth = [4.0, 8.0, 12.0].contains(lineWidth) ? lineWidth : 4
        if lastMode == .off { lastMode = .spotlight }
        if var position = compactToolbarPosition {
            if position.xFraction.isFinite && position.yFraction.isFinite {
                position.xFraction = min(1, max(0, position.xFraction))
                position.yFraction = min(1, max(0, position.yFraction))
                compactToolbarPosition = position
            } else { compactToolbarPosition = nil }
        }
    }

    public static func load(from data: Data?) -> Preferences {
        guard let data, var value = try? JSONDecoder().decode(Preferences.self, from: data) else { return Preferences() }
        value.normalize()
        return value
    }
}

public enum SessionMode: String, Codable, Sendable {
    case off, spotlight, annotate
}

public struct Session: Sendable {
    public private(set) var mode: SessionMode = .off
    public var document = DrawingDocument()

    public init() {}
    public mutating func setMode(_ newMode: SessionMode) {
        document.deselect()
        if newMode == .off { document.reset() }
        mode = newMode
    }
    public mutating func toggle() { setMode(mode == .off ? .spotlight : .off) }
    public mutating func toggleAnnotation() { setMode(mode == .annotate ? .spotlight : .annotate) }
}

public struct ReleaseVersion: Comparable, Equatable, Sendable {
    private let components: [Int]

    public init?(_ value: String) {
        let cleaned = value.hasPrefix("v") ? String(value.dropFirst()) : value
        let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        let values = parts.compactMap { Int($0) }
        guard values.count == parts.count else { return nil }
        components = values + Array(repeating: 0, count: 3 - values.count)
    }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.components.lexicographicallyPrecedes(rhs.components) }
}
