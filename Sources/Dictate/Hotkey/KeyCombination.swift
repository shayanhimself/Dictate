import AppKit
import Carbon.HIToolbox

/// A regular key with modifiers, such as ⌃⌥D, or a function key on its own.
struct KeyCombination: Hashable, Sendable {
    let keyCode: UInt16
    /// As labelled on the keyboard layout in use when it was chosen.
    let keyName: String
    private let modifierBits: UInt

    var modifiers: NSEvent.ModifierFlags { .init(rawValue: modifierBits) }

    init(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, keyName: String) {
        self.keyCode = keyCode
        self.keyName = keyName
        modifierBits = modifiers.intersection([.control, .option, .shift, .command]).rawValue
    }

    /// Nil if a key press cannot be a shortcut.
    init?(_ event: NSEvent) {
        let functionKey = Self.functionKeys.firstIndex(of: Int(event.keyCode))
        let name: String
        if let functionKey {
            name = "F\(functionKey + 1)"
        } else if let special = Self.specialKeys[Int(event.keyCode)] {
            name = special
        } else if let character = event.characters(byApplyingModifiers: [])?.unicodeScalars.first,
            character.value > 0x20, !(0xF700...0xF8FF).contains(character.value)
        {
            name = String(character).uppercased()
        } else {
            return nil
        }
        self.init(keyCode: event.keyCode, modifiers: event.modifierFlags, keyName: name)
        if modifiers.isEmpty, functionKey == nil { return nil }
    }

    var name: String { Self.modifierNames.filter { modifiers.contains($0.flag) }.map(\.symbol).joined() + keyName }

    /// For VoiceOver.
    var spokenName: String {
        (Self.modifierNames.filter { modifiers.contains($0.flag) }.map(\.word) + [keyName]).joined(separator: " ")
    }

    // MARK: Stored in the settings

    init?(storedValue: String) {
        let parts = storedValue.split(separator: " ", maxSplits: 2)
        guard parts.count == 3, let keyCode = UInt16(parts[0]), let modifiers = UInt(parts[1]) else { return nil }
        self.init(keyCode: keyCode, modifiers: .init(rawValue: modifiers), keyName: String(parts[2]))
    }

    var storedValue: String { "\(keyCode) \(modifierBits) \(keyName)" }

    // MARK: Names

    private static let modifierNames: [(flag: NSEvent.ModifierFlags, symbol: String, word: String)] = [
        (.control, "⌃", "Control"), (.option, "⌥", "Option"), (.shift, "⇧", "Shift"), (.command, "⌘", "Command"),
    ]

    /// F1 to F20.
    private static let functionKeys = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    private static let specialKeys = [
        kVK_Space: "Space", kVK_Return: "Return", kVK_ANSI_KeypadEnter: "Enter", kVK_Tab: "Tab",
        kVK_Escape: "Esc", kVK_Delete: "Delete", kVK_ForwardDelete: "Forward Delete", kVK_Home: "Home",
        kVK_End: "End", kVK_PageUp: "Page Up", kVK_PageDown: "Page Down", kVK_LeftArrow: "Left Arrow",
        kVK_RightArrow: "Right Arrow", kVK_UpArrow: "Up Arrow", kVK_DownArrow: "Down Arrow",
    ]
}
