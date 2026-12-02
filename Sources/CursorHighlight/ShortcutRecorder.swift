import AppKit
import Carbon
import HighlightCore
import SwiftUI

extension ShortcutAction {
    var title: String {
        switch self {
        case .toggle: "Toggle highlight"
        case .annotate: "Toggle annotation"
        case .screenshot: "Take screenshot"
        }
    }
    var hotkeyCommand: GlobalHotKeys.Command {
        switch self {
        case .toggle: .toggle
        case .annotate: .annotate
        case .screenshot: .screenshot
        }
    }
}

extension GlobalKeyboardShortcut {
    init(event: NSEvent) {
        var modifiers: ShortcutModifiers = []
        if event.modifierFlags.contains(.control) { modifiers.insert(.control) }
        if event.modifierFlags.contains(.option) { modifiers.insert(.option) }
        if event.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
        if event.modifierFlags.contains(.command) { modifiers.insert(.command) }
        self.init(keyCode: UInt32(event.keyCode), modifiers: modifiers)
    }
    var carbonModifiers: UInt32 {
        var value: UInt32 = 0
        if modifiers.contains(.control) { value |= UInt32(controlKey) }
        if modifiers.contains(.option) { value |= UInt32(optionKey) }
        if modifiers.contains(.shift) { value |= UInt32(shiftKey) }
        if modifiers.contains(.command) { value |= UInt32(cmdKey) }
        return value
    }
    var displayString: String {
        (modifiers.contains(.control) ? "⌃" : "") + (modifiers.contains(.option) ? "⌥" : "")
            + (modifiers.contains(.shift) ? "⇧" : "") + (modifiers.contains(.command) ? "⌘" : "") + keyTitle
    }
    private var keyTitle: String {
        let special: [UInt32: String] = [36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "Esc", 71: "Clear", 76: "⌤",
            96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9", 103: "F11", 105: "F13",
            106: "F16", 107: "F14", 109: "F10", 111: "F12", 113: "F15", 114: "Help", 115: "Home",
            116: "PgUp", 117: "⌦", 118: "F4", 119: "End", 120: "F2", 121: "PgDn", 122: "F1",
            123: "←", 124: "→", 125: "↓", 126: "↑", 64: "F17", 79: "F18", 80: "F19", 90: "F20"]
        if let label = special[keyCode] { return label }
        let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource().takeRetainedValue()
        if let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) {
            let data = unsafeBitCast(raw, to: CFData.self)
            if let bytes = CFDataGetBytePtr(data) {
                let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
                var state: UInt32 = 0
                var count = 0
                var characters = [UniChar](repeating: 0, count: 8)
                let status = characters.withUnsafeMutableBufferPointer { buffer in
                    UCKeyTranslate(layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                   OptionBits(kUCKeyTranslateNoDeadKeysBit), &state, buffer.count, &count, buffer.baseAddress!)
                }
                if status == noErr, count > 0 {
                    return String(utf16CodeUnits: characters, count: count).uppercased()
                }
            }
        }
        return "Key \(keyCode)"
    }
}

@MainActor
struct ShortcutRecorder: NSViewRepresentable {
    @ObservedObject var controller: AppController
    let action: ShortcutAction

    func makeNSView(context: Context) -> ShortcutRecorderButton {
        let button = ShortcutRecorderButton()
        button.bezelStyle = .rounded
        button.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        button.setAccessibilityLabel(action.title + " keyboard shortcut")
        button.onBegin = { [weak controller] in controller?.beginShortcutRecording(action) }
        button.onCancel = { [weak controller] in controller?.cancelShortcutRecording(action: action) }
        button.onRecord = { [weak controller] value in controller?.recordShortcut(value, for: action) }
        return button
    }
    func updateNSView(_ button: ShortcutRecorderButton, context: Context) {
        button.isRecording = controller.recordingShortcut == action
        button.title = button.isRecording ? "Press shortcut…" : controller.preferences.shortcuts[action].displayString
        button.toolTip = "Click to record · Esc to cancel"
        button.setAccessibilityValue(button.title)
    }
}

@MainActor
final class ShortcutRecorderButton: NSButton {
    var isRecording = false
    var onBegin: (() -> Void)?
    var onCancel: (() -> Void)?
    var onRecord: ((GlobalKeyboardShortcut) -> Void)?
    override var acceptsFirstResponder: Bool { true }

    init() {
        super.init(frame: .zero)
        target = self; action = #selector(toggleRecording)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func toggleRecording() {
        if isRecording { cancel() }
        else {
            // Changing first responder cancels any other recorder before suspending the hotkeys.
            guard window?.makeFirstResponder(self) == true else { return }
            isRecording = true; onBegin?()
        }
    }
    override func resignFirstResponder() -> Bool {
        if isRecording { isRecording = false; onCancel?() }
        return super.resignFirstResponder()
    }
    override func keyDown(with event: NSEvent) {
        if isRecording { capture(event) } else { super.keyDown(with: event) }
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording else { return super.performKeyEquivalent(with: event) }
        capture(event)
        return true
    }
    private func capture(_ event: NSEvent) {
        if event.keyCode == 53 { cancel(); return }
        if event.isARepeat { return }
        isRecording = false
        onRecord?(GlobalKeyboardShortcut(event: event))
        window?.makeFirstResponder(nil)
    }
    private func cancel() {
        isRecording = false; onCancel?()
        window?.makeFirstResponder(nil)
    }
}
