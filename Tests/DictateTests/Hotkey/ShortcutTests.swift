import AppKit
import Carbon.HIToolbox
import Testing

@testable import Dictate

@MainActor @Suite struct ShortcutTests {
    private func press(_ keyCode: Int, _ modifiers: NSEvent.ModifierFlags) -> KeyCombination? {
        KeyCombination(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                keyCode: UInt16(keyCode))!)
    }

    @Test func combinationIsNamedLikeInMenus() {
        #expect(press(kVK_Space, [.option, .control])?.name == "⌃⌥Space")
        #expect(press(kVK_Space, [.command, .shift])?.spokenName == "Shift Command Space")
        #expect(press(kVK_F5, [.function])?.name == "F5")
        #expect(press(kVK_F5, [])?.name == "F5")
        #expect(press(kVK_ANSI_1, [.option])?.name.hasPrefix("⌥") == true)
    }

    @Test func regularKeyNeedsAModifier() {
        #expect(press(kVK_Space, []) == nil)
        #expect(press(kVK_Escape, []) == nil)
        // Fn and Caps Lock are not modifiers here.
        #expect(press(kVK_LeftArrow, [.function, .numericPad]) == nil)
        #expect(press(kVK_Space, .capsLock) == nil)
    }

    @Test(arguments: [
        Shortcut.key(.leftCommand), .key(.rightCommand), .key(.function),
        .combination(KeyCombination(keyCode: 2, modifiers: [.control, .option], keyName: "D")),
        .combination(KeyCombination(keyCode: 117, modifiers: [.shift], keyName: "Forward Delete")),
        .combination(KeyCombination(keyCode: 96, modifiers: [], keyName: "F5")),
    ])
    func storedValueIsReadBack(shortcut: Shortcut) {
        #expect(Shortcut(storedValue: shortcut.storedValue) == shortcut)
    }

    @Test func damagedStoredValueIsRefused() {
        #expect(Shortcut(storedValue: "") == nil)
        #expect(Shortcut(storedValue: "2 D") == nil)
        #expect(Shortcut(storedValue: "x 0 D") == nil)
    }
}
