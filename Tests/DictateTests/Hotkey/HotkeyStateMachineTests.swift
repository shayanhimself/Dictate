import Testing

@testable import Dictate

@Suite struct HotkeyStateMachineTests {
    private typealias Step = (HotkeyStateMachine.Input, Double)

    private func outputs(_ steps: [Step]) -> [HotkeyStateMachine.Output?] {
        var machine = HotkeyStateMachine()
        return steps.map { machine.handle($0.0, at: $0.1) }
    }

    private let doubleTap: [Step] = [(.down, 0), (.up, 0.1), (.down, 0.3), (.up, 0.4)]

    @Test func holdFinishesOnRelease() {
        #expect(outputs([(.down, 0), (.up, 1)]) == [.pressed, .finished])
    }

    @Test func singleTapIsDiscarded() {
        #expect(outputs([(.down, 0), (.up, 0.2)]) == [.pressed, .cancelled])
    }

    @Test func shortcutCancelsHold() {
        #expect(outputs([(.down, 0), (.otherInput, 0.5), (.up, 1)]) == [.pressed, .cancelled, nil])
    }

    @Test func doubleTapRecordsFromSecondPress() {
        #expect(outputs(doubleTap) == [.pressed, .cancelled, .pressed, .handsFreeStarted])
    }

    @Test func tapsTooFarApartAreSeparate() {
        #expect(outputs([(.down, 0), (.up, 0.1), (.down, 0.5), (.up, 0.6)]) == [.pressed, .cancelled, .pressed, .cancelled])
    }

    @Test func typingBetweenTapsIsNotADoubleTap() {
        let steps: [Step] = [(.down, 0), (.up, 0.1), (.otherInput, 0.15), (.down, 0.3), (.up, 0.4)]
        #expect(outputs(steps) == [.pressed, .cancelled, nil, .pressed, .cancelled])
    }

    @Test func holdingTheSecondTapIsAHold() {
        #expect(outputs([(.down, 0), (.up, 0.1), (.down, 0.3), (.up, 2)]) == [.pressed, .cancelled, .pressed, .finished])
    }

    @Test func otherInputDoesNotEndHandsFree() {
        let result = outputs(doubleTap + [(.otherInput, 5), (.otherInput, 6), (.down, 9), (.up, 9.1)])
        #expect(result.suffix(4) == [nil, nil, nil, .finished])
    }

    @Test func shortcutDoesNotFinishHandsFree() {
        let shortcut: [Step] = [(.down, 5), (.otherInput, 5.1), (.up, 5.2)]
        let result = outputs(doubleTap + shortcut + [(.down, 9), (.up, 9.1)])
        #expect(result.suffix(5) == [nil, nil, nil, nil, .finished])
    }

    @Test func handsFreeCanBeTurnedOff() {
        var machine = HotkeyStateMachine()
        machine.allowsHandsFree = false
        #expect(doubleTap.map { machine.handle($0.0, at: $0.1) } == [.pressed, .cancelled, .pressed, .cancelled])
    }

    @Test func escapeWorksInEveryState() {
        let paths: [[Step]] = [
            [], [(.down, 0)], [(.down, 0), (.up, 0.1)], doubleTap, doubleTap + [(.down, 5)],
        ]
        for path in paths {
            // Releasing Right Command afterwards must not insert anything either.
            #expect(outputs(path + [(.escape, 6), (.up, 6.1)]).suffix(2) == [.escaped, nil])
        }
    }

    // MARK: A key that needs a double tap

    private func doubleTapOutputs(_ steps: [Step]) -> [HotkeyStateMachine.Output?] {
        var machine = HotkeyStateMachine()
        machine.needsDoubleTap = true
        // It has no other way to start, so the setting does not apply.
        machine.allowsHandsFree = false
        return steps.map { machine.handle($0.0, at: $0.1) }
    }

    @Test func singlePressesDoNotEvenStartRecording() {
        let presses: [[Step]] = [
            [(.down, 0), (.up, 0.1)], [(.down, 0), (.up, 2)], [(.down, 0), (.otherInput, 0.1), (.up, 0.2)],
            // ⌘C and ⌘V, quickly.
            [(.down, 0), (.otherInput, 0.1), (.up, 0.2), (.down, 0.3), (.otherInput, 0.4), (.up, 0.5)],
            // Taps too far apart.
            [(.down, 0), (.up, 0.1), (.down, 0.6), (.up, 0.7)],
        ]
        for press in presses { #expect(doubleTapOutputs(press).allSatisfy { $0 == nil }) }
    }

    @Test func doubleTapStartsAndATapFinishes() {
        let result = doubleTapOutputs(doubleTap + [(.down, 5), (.up, 5.1)])
        #expect(result == [nil, nil, .pressed, .handsFreeStarted, nil, .finished])
    }

    @Test func holdingTheSecondTapRecordsUntilRelease() {
        #expect(doubleTapOutputs([(.down, 0), (.up, 0.1), (.down, 0.3), (.up, 3)]) == [nil, nil, .pressed, .finished])
    }

    @Test func tapBeforeAShortcutIsDiscarded() {
        let steps: [Step] = [(.down, 0), (.up, 0.1), (.down, 0.3), (.otherInput, 0.4), (.up, 0.5)]
        #expect(doubleTapOutputs(steps) == [nil, nil, .pressed, .cancelled, nil])
    }

    @Test func holdOrShortcutDoesNotFinish() {
        let steps: [Step] = [(.down, 5), (.up, 6), (.down, 7), (.otherInput, 7.1), (.up, 7.2), (.down, 9), (.up, 9.1)]
        #expect(doubleTapOutputs(doubleTap + steps).suffix(7) == [nil, nil, nil, nil, nil, nil, .finished])
    }
}
