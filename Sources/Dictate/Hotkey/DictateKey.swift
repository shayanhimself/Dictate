import AppKit
import Carbon.HIToolbox

/// The key to hold or double-tap. The raw values are stored in the settings.
enum DictateKey: String, CaseIterable, Sendable {
    case leftCommand, rightCommand, rightOption, function

    var name: String {
        switch self {
        case .leftCommand: "Left ⌘"
        case .rightCommand: "Right ⌘"
        case .rightOption: "Right ⌥"
        case .function: "Fn"
        }
    }

    /// For VoiceOver.
    var spokenName: String {
        switch self {
        case .leftCommand: "Left Command"
        case .rightCommand: "Right Command"
        case .rightOption: "Right Option"
        case .function: "Function"
        }
    }

    var keyCode: UInt16 {
        switch self {
        case .leftCommand: UInt16(kVK_Command)
        case .rightCommand: UInt16(kVK_RightCommand)
        case .rightOption: UInt16(kVK_RightOption)
        case .function: UInt16(kVK_Function)
        }
    }

    /// Set in an event's flags while this key is down. Unlike `modifier`, it tells right from left.
    var deviceBit: UInt {
        switch self {
        case .leftCommand: 0x08  // NX_DEVICELCMDKEYMASK
        case .rightCommand: 0x10  // NX_DEVICERCMDKEYMASK
        case .rightOption: 0x40  // NX_DEVICERALTKEYMASK
        case .function: NSEvent.ModifierFlags.function.rawValue
        }
    }

    var modifier: NSEvent.ModifierFlags {
        switch self {
        case .leftCommand, .rightCommand: .command
        case .rightOption: .option
        case .function: .function
        }
    }

    /// Holding one of these as well means a normal shortcut.
    var otherModifiers: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags([.shift, .control, .option, .command]).subtracting(modifier)
    }
}
