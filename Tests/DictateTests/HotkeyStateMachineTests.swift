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
}

@MainActor
@Test func pillTimeShowsElapsedThenCountdown() {
    #expect(DictationController.time(after: 29) == nil)
    #expect(DictationController.time(after: 65.5) == .elapsed(65))
    #expect(DictationController.time(after: 570) == .remaining(30))
    #expect(DictationController.time(after: 601) == .remaining(0))
}
