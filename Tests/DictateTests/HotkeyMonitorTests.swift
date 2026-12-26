import AppKit
import Testing

@testable import Dictate

@MainActor @Suite struct HotkeyMonitorTests {
    private nonisolated static let left: (code: UInt16, flag: UInt) = (55, 0x08)
    private nonisolated static let right: (code: UInt16, flag: UInt) = (54, 0x10)
    private nonisolated static let command = NSEvent.ModifierFlags.command.rawValue

    private func outputs(_ events: [NSEvent], key: DictateKey = .rightCommand) -> [HotkeyStateMachine.Output] {
        let monitor = HotkeyMonitor()
        monitor.key = key
        var outputs: [HotkeyStateMachine.Output] = []
        monitor.onEvent = { outputs.append($0) }
        events.forEach(monitor.handle)
        return outputs
    }

    /// - Parameter flags: the device bits of the Command keys that are down after the event.
    private func change(_ code: UInt16, flags: UInt, at time: Double) -> NSEvent {
        key(.flagsChanged, code, flags: flags, at: time)
    }

    private func key(_ type: NSEvent.EventType, _ code: UInt16, flags: UInt, at time: Double) -> NSEvent {
        NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: .init(rawValue: flags == 0 ? 0 : flags | Self.command),
            timestamp: time, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: code)!
    }

    @Test func rightCommandHolds() {
        let right = Self.right
        #expect(outputs([change(right.code, flags: right.flag, at: 1), change(right.code, flags: 0, at: 2)]) == [.pressed, .finished])
    }

    @Test func leftCommandDoesNothing() {
        let left = Self.left
        let events = [
            change(left.code, flags: left.flag, at: 1), change(left.code, flags: 0, at: 1.1),
            change(left.code, flags: left.flag, at: 1.3), change(left.code, flags: 0, at: 3),
        ]
        #expect(outputs(events) == [])
    }

    @Test func shortcutCancels() {
        let right = Self.right
        let events = [
            change(right.code, flags: right.flag, at: 1), key(.keyDown, 8, flags: right.flag, at: 1.5),
            change(right.code, flags: 0, at: 2),
        ]
        #expect(outputs(events) == [.pressed, .cancelled])
    }

    @Test func missedReleaseDoesNotLoseTheNextPress() {
        let right = Self.right
        let events = [
            // The release after this shortcut never arrives.
            change(right.code, flags: right.flag, at: 1), key(.keyDown, 12, flags: right.flag, at: 1.1),
            change(right.code, flags: right.flag, at: 60), change(right.code, flags: 0, at: 62),
        ]
        #expect(outputs(events) == [.pressed, .cancelled, .pressed, .finished])
    }

    @Test(arguments: [(DictateKey.rightOption, UInt(0x80040)), (.function, 0x800000)])
    func otherKeysHold(key: DictateKey, flags: UInt) {
        func change(_ flags: UInt, at time: Double) -> NSEvent {
            NSEvent.keyEvent(
                with: .flagsChanged, location: .zero, modifierFlags: .init(rawValue: flags), timestamp: time,
                windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                keyCode: key.keyCode)!
        }
        #expect(outputs([change(flags, at: 1), change(0, at: 2)], key: key) == [.pressed, .finished])
        // With Shift it is a normal shortcut.
        let shift = NSEvent.ModifierFlags.shift.rawValue
        #expect(outputs([change(flags | shift, at: 1), change(shift, at: 2)], key: key) == [])
    }

    @Test func changingTheKeyWorksAtOnce() {
        let right = Self.right
        let monitor = HotkeyMonitor()
        var outputs: [HotkeyStateMachine.Output] = []
        monitor.onEvent = { outputs.append($0) }
        monitor.key = .rightOption
        monitor.handle(change(right.code, flags: right.flag, at: 1))
        monitor.handle(change(right.code, flags: 0, at: 2))
        #expect(!outputs.contains(.pressed))
        monitor.key = .rightCommand
        monitor.handle(change(right.code, flags: right.flag, at: 3))
        #expect(outputs.contains(.pressed))
    }
}
