import AppKit
import Carbon
import HighlightCore

/// Registered commands, not a global keyboard listener. No accessibility grant is needed.
@MainActor
final class GlobalHotKeys {
    enum Command: UInt32 { case toggle = 1, annotate, escape, screenshot }
    var onCommand: ((Command) -> Void)?
    private var handler: EventHandlerRef?
    private var registrations: [Command: EventHotKeyRef] = [:]
    private let signature = UInt32.random(in: 1...UInt32.max)

    init() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, pointer in
            guard let event, let pointer else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard status == noErr else { return status }
            let hotkeyID = identifier
            return MainActor.assumeIsolated {
                let owner = Unmanaged<GlobalHotKeys>.fromOpaque(pointer).takeUnretainedValue()
                guard hotkeyID.signature == owner.signature, let command = Command(rawValue: hotkeyID.id) else {
                    return OSStatus(eventNotHandledErr)
                }
                owner.onCommand?(command)
                return noErr
            }
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    @discardableResult
    func register(_ command: Command, shortcut: GlobalKeyboardShortcut? = nil) -> Bool {
        guard handler != nil else { return false }
        if registrations[command] != nil { return true }
        let key: UInt32
        let modifiers: UInt32
        if command == .escape {
            key = UInt32(kVK_Escape); modifiers = 0
        } else {
            let action: ShortcutAction = command == .toggle ? .toggle : command == .annotate ? .annotate : .screenshot
            let value = shortcut ?? action.defaultShortcut
            guard value.isValid else { return false }
            key = value.keyCode; modifiers = value.carbonModifiers
        }
        var reference: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: signature, id: command.rawValue)
        let status = RegisterEventHotKey(key, modifiers, identifier, GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else { return false }
        registrations[command] = reference
        return true
    }

    func unregister(_ command: Command) {
        if let reference = registrations.removeValue(forKey: command) { UnregisterEventHotKey(reference) }
    }

    func suspendConfiguredShortcuts() {
        for action in ShortcutAction.allCases { unregister(action.hotkeyCommand) }
    }

    func apply(_ bindings: ShortcutBindings) -> [ShortcutAction] {
        suspendConfiguredShortcuts()
        return ShortcutAction.allCases.filter { !register($0.hotkeyCommand, shortcut: bindings[$0]) }
    }

    func stop() {
        for command in Array(registrations.keys) { unregister(command) }
        if let handler { RemoveEventHandler(handler); self.handler = nil }
    }
}
