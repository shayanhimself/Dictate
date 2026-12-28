import AppKit
import Testing

@testable import Dictate

@MainActor @Suite struct HotkeyMonitorTests {
    private nonisolated static let left: (code: UInt16, flag: UInt) = (55, 0x08)
    private nonisolated static let right: (code: UInt16, flag: UInt) = (54, 0x10)
    private nonisolated static let command = NSEvent.ModifierFlags.command.rawValue

    private func outputs(_ events: [NSEvent], key: DictateKey = .rightCommand) -> [HotkeyStateMachine.Output] {
        let monitor = HotkeyMonitor()
        monitor.shortcut = .key(key)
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

    @Test func leftCommandNeedsADoubleTap() {
        let left = Self.left
        func press(at time: Double) -> [NSEvent] {
            [change(left.code, flags: left.flag, at: time), change(left.code, flags: 0, at: time + 0.1)]
        }
        #expect(outputs(press(at: 1) + press(at: 3), key: .leftCommand) == [])
        let events = press(at: 1) + press(at: 1.3) + press(at: 5)
        #expect(outputs(events, key: .leftCommand) == [.pressed, .handsFreeStarted, .finished])
        #expect(outputs(events, key: .rightCommand) == [])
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
        monitor.shortcut = .key(.rightOption)
        monitor.handle(change(right.code, flags: right.flag, at: 1))
        monitor.handle(change(right.code, flags: 0, at: 2))
        #expect(!outputs.contains(.pressed))
        monitor.shortcut = .key(.rightCommand)
        monitor.handle(change(right.code, flags: right.flag, at: 3))
        #expect(outputs.contains(.pressed))
    }

    // MARK: Without the Accessibility permission

    private func outputs(_ readings: [(KeyReading, Double)]) -> [HotkeyStateMachine.Output] {
        let monitor = HotkeyMonitor()
        var outputs: [HotkeyStateMachine.Output] = []
        monitor.onEvent = { outputs.append($0) }
        for (reading, time) in readings { monitor.handle(reading, at: time) }
        return outputs
    }

    private func reading(_ isDown: Bool, otherModifiers: Bool = false, inputs: UInt32 = 0) -> KeyReading {
        KeyReading(isDown: isDown, hasOtherModifiers: otherModifiers, inputCount: inputs)
    }

    @Test func readKeyHoldsAndDoubleTaps() {
        #expect(outputs([(reading(true), 1), (reading(false), 2)]) == [.pressed, .finished])
        let doubleTap = [(reading(true), 1), (reading(false), 1.1), (reading(true), 1.3), (reading(false), 1.4)]
        #expect(outputs(doubleTap) == [.pressed, .cancelled, .pressed, .handsFreeStarted])
    }

    @Test func typingBeforeAHoldDoesNotCancelIt() {
        #expect(outputs([(reading(true, inputs: 9), 1), (reading(false, inputs: 9), 2)]) == [.pressed, .finished])
    }

    @Test func anotherKeyOrModifierCancelsAReadKey() {
        for other in [reading(true, inputs: 1), reading(true, otherModifiers: true)] {
            #expect(outputs([(reading(true), 1), (other, 1.5), (reading(false, inputs: 1), 2)]) == [.pressed, .cancelled])
        }
        // Noticed only on release.
        #expect(outputs([(reading(true), 1), (reading(false, inputs: 1), 2)]) == [.pressed, .cancelled])
    }

    @Test func readKeyWithAnotherModifierDoesNothing() {
        let readings = [
            (reading(true, otherModifiers: true), 1.0), (reading(true), 1.2), (reading(false), 2),
        ]
        #expect(outputs(readings) == [])
    }

    @Test func otherKeysDoNotCancelACombination() {
        let monitor = HotkeyMonitor()
        monitor.shortcut = .combination(KeyCombination(keyCode: 2, modifiers: [.control, .option], keyName: "D"))
        var outputs: [HotkeyStateMachine.Output] = []
        monitor.onEvent = { outputs.append($0) }
        monitor.handle(key(.keyDown, 2, flags: 0, at: 1))
        monitor.handle(change(Self.right.code, flags: Self.right.flag, at: 1.1))
        #expect(outputs == [])
        monitor.handle(key(.keyDown, 53, flags: 0, at: 1.2))
        #expect(outputs == [.escaped])
    }

    @Test func keyReaderReportsARelease() async throws {
        // Nobody holds the key during the test, so the reader finds that it was released.
        var readings: [KeyReading] = []
        let reader = KeyReader(.rightCommand, after: reading(true)) { reading, _ in readings.append(reading) }
        for _ in 0..<100 where readings.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        reader.stop()
        #expect(readings.map(\.isDown) == [false])
    }
}
