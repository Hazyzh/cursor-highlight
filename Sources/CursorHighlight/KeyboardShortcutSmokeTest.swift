import AppKit
import HighlightCore

/// Real Carbon registration and local recorder events, with isolated preferences and no posted input.
@MainActor
enum KeyboardShortcutSmokeTest {
    static func run() throws {
        let modifiers: ShortcutModifiers = [.control, .option, .shift, .command]
        let probe = GlobalHotKeys()
        var available: [GlobalKeyboardShortcut] = []
        for key: UInt32 in [38, 40, 37, 41, 39, 42, 45, 46, 34, 31, 35, 17] {
            probe.unregister(.toggle)
            let shortcut = GlobalKeyboardShortcut(keyCode: key, modifiers: modifiers)
            if probe.register(.toggle, shortcut: shortcut) { available.append(shortcut) }
            if available.count == 5 { break }
        }
        probe.stop()
        precondition(available.count == 5, "Need five unused test combinations")
        var preferences = Preferences()
        for (index, action) in ShortcutAction.allCases.enumerated() { preferences.shortcuts[action] = available[index] }
        let domain = "com.hazyzh.CursorHighlight.shortcuts.smoke.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.set(try JSONEncoder().encode(preferences), forKey: "native.preferences.v1")
        let controller = AppController(defaults: defaults)
        controller.start()
        defer { controller.stop(); defaults.removePersistentDomain(forName: domain) }
        precondition(controller.shortcutError == nil)

        let panel = OverlayPanel(contentRect: NSRect(x: 0, y: 0, width: 240, height: 60), styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        defer { panel.close() }
        let button = ShortcutRecorderButton()
        controller.settingsPage = .shortcuts
        button.frame = NSRect(x: 10, y: 10, width: 200, height: 30)
        button.onBegin = { controller.beginShortcutRecording(.screenshot) }
        button.onCancel = { controller.cancelShortcutRecording(action: .screenshot) }
        button.onRecord = { controller.recordShortcut($0, for: .screenshot) }
        let content = NSView(frame: panel.contentLayoutRect)
        panel.contentView = content; content.addSubview(button)
        func event(_ shortcut: GlobalKeyboardShortcut) -> NSEvent {
            var flags: NSEvent.ModifierFlags = []
            if shortcut.modifiers.contains(.control) { flags.insert(.control) }
            if shortcut.modifiers.contains(.option) { flags.insert(.option) }
            if shortcut.modifiers.contains(.shift) { flags.insert(.shift) }
            if shortcut.modifiers.contains(.command) { flags.insert(.command) }
            return NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, characters: "n", charactersIgnoringModifiers: "n", isARepeat: false, keyCode: UInt16(shortcut.keyCode))!
        }

        button.performClick(nil)
        precondition(controller.recordingShortcut == .screenshot)
        precondition(button.performKeyEquivalent(with: event(available[3])))
        precondition(controller.recordingShortcut == nil && controller.preferences.shortcuts.screenshot == available[3])
        precondition(controller.shortcutError == nil)
        let saved = controller.preferences.shortcuts
        let reloaded = AppController(defaults: defaults)
        precondition(reloaded.preferences.shortcuts == saved)
        reloaded.stop()

        // A second registrar simulates another application occupying a proposed combination.
        let other = GlobalHotKeys()
        defer { other.stop() }
        precondition(other.register(.toggle, shortcut: available[4]))
        button.performClick(nil)
        button.keyDown(with: event(available[4]))
        precondition(controller.preferences.shortcuts == saved && controller.shortcutError != nil)
        precondition(!other.register(.annotate, shortcut: saved.screenshot), "The old shortcut must remain registered after rollback")
        other.unregister(.toggle)

        button.performClick(nil)
        button.keyDown(with: event(saved.toggle))
        precondition(controller.preferences.shortcuts == saved && controller.shortcutError?.contains("already assigned") == true)
        button.performClick(nil)
        button.keyDown(with: event(GlobalKeyboardShortcut(keyCode: 0, modifiers: [])))
        precondition(controller.preferences.shortcuts == saved && controller.shortcutError != nil)
        button.performClick(nil)
        button.keyDown(with: event(GlobalKeyboardShortcut(keyCode: 53, modifiers: [])))
        precondition(controller.recordingShortcut == nil && controller.preferences.shortcuts == saved)
        button.performClick(nil)
        panel.makeFirstResponder(nil)
        precondition(controller.recordingShortcut == nil && controller.preferences.shortcuts == saved)
        button.performClick(nil)
        controller.settingsPage = .general
        precondition(controller.recordingShortcut == nil && controller.preferences.shortcuts == saved,
                     "Leaving the keyboard page must cancel recording and restore shortcuts")
        panel.makeFirstResponder(nil)

        // Multiple startup conflicts must be repairable one binding at a time.
        controller.beginShortcutRecording(.screenshot)
        precondition(other.register(.toggle, shortcut: saved.toggle))
        precondition(other.register(.annotate, shortcut: saved.annotate))
        controller.recordShortcut(available[4], for: .screenshot)
        precondition(controller.preferences.shortcuts.screenshot == available[4])
        other.stop()
        controller.beginShortcutRecording(.screenshot)
        controller.cancelShortcutRecording()
        precondition(controller.shortcutError == nil)

        let defaultsProbe = GlobalHotKeys()
        let defaultsAvailable = defaultsProbe.apply(ShortcutBindings()).isEmpty
        defaultsProbe.stop()
        let beforeReset = controller.preferences.shortcuts
        controller.resetKeyboardShortcuts()
        precondition(controller.preferences.shortcuts == (defaultsAvailable ? ShortcutBindings() : beforeReset))
        print("Keyboard shortcut smoke test passed: recorder input, live registration, persistence, conflicts/rollback, duplicate/invalid rejection, cancellation, defaults and repairing multiple conflicts.")
    }
}
