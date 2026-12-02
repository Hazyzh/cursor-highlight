import AppKit
import Carbon

/// Registered commands, not a global keyboard listener. No accessibility grant is needed.
@MainActor
final class GlobalHotKeys {
    enum Command: UInt32 { case toggle = 1, annotate, escape, screenshot }
    var onCommand: ((Command) -> Void)?
    private var handler: EventHandlerRef?
    private var registrations: [Command: EventHotKeyRef] = [:]

    init() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, pointer in
            guard let event, let pointer else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard status == noErr, let command = Command(rawValue: identifier.id) else { return status }
            MainActor.assumeIsolated {
                Unmanaged<GlobalHotKeys>.fromOpaque(pointer).takeUnretainedValue().onCommand?(command)
            }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    @discardableResult
    func register(_ command: Command) -> Bool {
        guard handler != nil else { return false }
        if registrations[command] != nil { return true }
        let key: UInt32
        let modifiers: UInt32
        switch command {
        case .toggle: key = UInt32(kVK_ANSI_X); modifiers = UInt32(optionKey)
        case .annotate: key = UInt32(kVK_ANSI_A); modifiers = UInt32(optionKey)
        case .escape: key = UInt32(kVK_Escape); modifiers = 0
        case .screenshot: key = UInt32(kVK_ANSI_A); modifiers = UInt32(cmdKey | controlKey)
        }
        var reference: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: 0x4355484C, id: command.rawValue)
        let status = RegisterEventHotKey(key, modifiers, identifier, GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else { return false }
        registrations[command] = reference
        return true
    }

    func unregister(_ command: Command) {
        if let reference = registrations.removeValue(forKey: command) { UnregisterEventHotKey(reference) }
    }

    func stop() {
        for command in Array(registrations.keys) { unregister(command) }
        if let handler { RemoveEventHandler(handler); self.handler = nil }
    }
}
