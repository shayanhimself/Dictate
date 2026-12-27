import Foundation
import Testing

@testable import Dictate

@MainActor @Suite struct PillPresenterTests {
    /// What the pill was told to show, without repeats.
    private final class Pill {
        private(set) var states: [PillState] = []
        func show(_ state: PillState) { if state != states.last { states.append(state) } }
    }

    /// Never started, so it does not listen to the keyboard or load a model.
    private func makeDictation() -> DictationController {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)/words.json")
        let transcriber = Transcriber()
        let corrector = CustomWordCorrector(list: CustomWordList(file: file))
        return DictationController(
            settings: AppSettings(), models: ModelLibrary(transcriber: transcriber, corrector: corrector),
            transcriber: transcriber, corrector: corrector)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(50)) }
        #expect(condition())
    }

    @Test func quickResultWaitsForTheClosingAnimation() async throws {
        let (dictation, pill) = (makeDictation(), Pill())
        let presenter = PillPresenter(dictation: dictation) { state, _ in pill.show(state) }
        defer { withExtendedLifetime(presenter) {} }
        dictation.events.send(.transcriptionStarted)
        dictation.events.send(.ended(.pasted))
        try await waitUntil { pill.states.last == .hidden }
        #expect(pill.states == [.transcribing, .pasted, .hidden])
    }

    @Test func problemIsShownForAMoment() async throws {
        let (dictation, pill) = (makeDictation(), Pill())
        let presenter = PillPresenter(dictation: dictation) { state, _ in pill.show(state) }
        defer { withExtendedLifetime(presenter) {} }
        dictation.events.send(.blocked("Not ready"))
        try await waitUntil { pill.states.last == .hidden }
        #expect(pill.states == [.message("Not ready"), .hidden])
    }

    @Test func escapeRemovesAMessage() async throws {
        let (dictation, pill) = (makeDictation(), Pill())
        let presenter = PillPresenter(dictation: dictation) { state, _ in pill.show(state) }
        defer { withExtendedLifetime(presenter) {} }
        dictation.events.send(.ended(.copied))
        try await waitUntil { pill.states == [.copied] }
        dictation.events.send(.discarded)
        try await waitUntil { pill.states == [.copied, .hidden] }
    }

    @Test func pillTimeShowsElapsedThenCountdown() {
        #expect(PillPresenter.time(after: 29) == nil)
        #expect(PillPresenter.time(after: 65.5) == .elapsed(65))
        #expect(PillPresenter.time(after: 570) == .remaining(30))
        #expect(PillPresenter.time(after: 601) == .remaining(0))
    }
}
