import Foundation

public struct ShortcutModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let control = Self(rawValue: 1 << 0)
    public static let option = Self(rawValue: 1 << 1)
    public static let shift = Self(rawValue: 1 << 2)
    public static let command = Self(rawValue: 1 << 3)
    public static let supported: Self = [.control, .option, .shift, .command]
}

public struct GlobalKeyboardShortcut: Codable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: ShortcutModifiers
    public init(keyCode: UInt32, modifiers: ShortcutModifiers) {
        self.keyCode = keyCode; self.modifiers = modifiers
    }
    public var isValid: Bool {
        keyCode <= 126 && keyCode != 53 && !(54...63).contains(keyCode)
            && modifiers.rawValue & ~ShortcutModifiers.supported.rawValue == 0
            && !modifiers.intersection([.control, .option, .command]).isEmpty
    }
}

public enum ShortcutAction: String, CaseIterable, Identifiable, Sendable {
    case toggle, annotate, screenshot
    public var id: String { rawValue }
    public var defaultShortcut: GlobalKeyboardShortcut {
        switch self {
        case .toggle: GlobalKeyboardShortcut(keyCode: 7, modifiers: .option)
        case .annotate: GlobalKeyboardShortcut(keyCode: 0, modifiers: .option)
        case .screenshot: GlobalKeyboardShortcut(keyCode: 0, modifiers: [.control, .command])
        }
    }
}

public struct ShortcutBindings: Codable, Equatable, Sendable {
    public var toggle = ShortcutAction.toggle.defaultShortcut
    public var annotate = ShortcutAction.annotate.defaultShortcut
    public var screenshot = ShortcutAction.screenshot.defaultShortcut
    public init() {}
    public subscript(action: ShortcutAction) -> GlobalKeyboardShortcut {
        get {
            switch action {
            case .toggle: toggle
            case .annotate: annotate
            case .screenshot: screenshot
            }
        }
        set {
            switch action {
            case .toggle: toggle = newValue
            case .annotate: annotate = newValue
            case .screenshot: screenshot = newValue
            }
        }
    }
    public var isValid: Bool {
        let values = ShortcutAction.allCases.map { self[$0] }
        return values.allSatisfy(\.isValid) && Set(values).count == values.count
    }
    private enum CodingKeys: String, CodingKey { case toggle, annotate, screenshot }
    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        toggle = (try? values.decode(GlobalKeyboardShortcut.self, forKey: .toggle)) ?? toggle
        annotate = (try? values.decode(GlobalKeyboardShortcut.self, forKey: .annotate)) ?? annotate
        screenshot = (try? values.decode(GlobalKeyboardShortcut.self, forKey: .screenshot)) ?? screenshot
        if !isValid { self = Self() }
    }
}
