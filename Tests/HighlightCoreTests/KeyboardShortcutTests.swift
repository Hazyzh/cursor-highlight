import Foundation
import Testing
@testable import HighlightCore

struct KeyboardShortcutTests {
    @Test func existingUsersReceiveOriginalShortcutsWithoutLosingPreferences() {
        let value = Preferences.load(from: Data(#"{"radius":177,"opacity":0.45,"tool":"pen","toolbarCollapsed":true}"#.utf8))
        #expect(value.radius == 177 && value.opacity == 0.45 && value.tool == .pen && value.toolbarCollapsed)
        #expect(value.shortcuts == ShortcutBindings())
        #expect(value.shortcuts.toggle == GlobalKeyboardShortcut(keyCode: 7, modifiers: .option))
        #expect(value.shortcuts.screenshot == GlobalKeyboardShortcut(keyCode: 0, modifiers: [.control, .command]))
    }

    @Test func customShortcutsSurviveReload() throws {
        var preferences = Preferences()
        preferences.radius = 180
        preferences.shortcuts.toggle = GlobalKeyboardShortcut(keyCode: 38, modifiers: [.control, .option])
        preferences.shortcuts.annotate = GlobalKeyboardShortcut(keyCode: 40, modifiers: [.command, .shift])
        preferences.shortcuts.screenshot = GlobalKeyboardShortcut(keyCode: 1, modifiers: [.control, .command, .shift])
        #expect(Preferences.load(from: try JSONEncoder().encode(preferences)) == preferences)
    }

    @Test func unsafeOrMalformedCombinationsAreRejected() {
        for shortcut in [GlobalKeyboardShortcut(keyCode: 0, modifiers: []),
                         GlobalKeyboardShortcut(keyCode: 0, modifiers: .shift),
                         GlobalKeyboardShortcut(keyCode: 53, modifiers: .command),
                         GlobalKeyboardShortcut(keyCode: 55, modifiers: .control),
                         GlobalKeyboardShortcut(keyCode: 999, modifiers: .option),
                         GlobalKeyboardShortcut(keyCode: 0, modifiers: ShortcutModifiers(rawValue: 256 | ShortcutModifiers.command.rawValue))] {
            #expect(!shortcut.isValid)
        }
        #expect(GlobalKeyboardShortcut(keyCode: 122, modifiers: .control).isValid)
        #expect(GlobalKeyboardShortcut(keyCode: 123, modifiers: [.control, .option]).isValid)
    }

    @Test func duplicateBindingsFallBackWithoutResettingOtherSettings() throws {
        var preferences = Preferences()
        preferences.radius = 190
        preferences.shortcuts.screenshot = preferences.shortcuts.toggle
        #expect(!preferences.shortcuts.isValid)
        let value = Preferences.load(from: try JSONEncoder().encode(preferences))
        #expect(value.radius == 190 && value.shortcuts == ShortcutBindings())
    }

    @Test func malformedShortcutFieldDoesNotDestroyOtherPreferencesOrValidBindings() {
        let malformed = Preferences.load(from: Data(#"{"radius":155,"shortcuts":{"screenshot":"bad"}}"#.utf8))
        #expect(malformed.radius == 155 && malformed.shortcuts == ShortcutBindings())
        let partial = Preferences.load(from: Data(#"{"radius":155,"shortcuts":{"toggle":{"keyCode":38,"modifiers":3}}}"#.utf8))
        #expect(partial.radius == 155)
        #expect(partial.shortcuts.toggle == GlobalKeyboardShortcut(keyCode: 38, modifiers: [.control, .option]))
        #expect(partial.shortcuts.annotate == ShortcutAction.annotate.defaultShortcut)
    }
}
