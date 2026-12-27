import Combine
import Foundation

/// Decides what the pill shows, and for how long, from what happens in a dictation.
@MainActor
final class PillPresenter {
    /// Show the elapsed time after this long.
    private static let elapsedDelay: TimeInterval = 30
    /// Count down for this long before the limit.
    private static let countdownLength: TimeInterval = 30
    private static let messageDuration: Duration = .seconds(2)
    private static let pastedDuration: Duration = .seconds(1.2)
    /// Long enough to read, because the user has to do something.
    private static let copiedDuration: Duration = .seconds(4)

    private let dictation: DictationController
    private let show: (PillState, Float) -> Void
    private var changes: Set<AnyCancellable> = []

    /// Shown for a moment.
    private var message: PillState? { didSet { stateChanged() } }
    private var messageTimeout: Task<Void, Never>?
    /// Until then the pill plays its closing animation, even if the text is already pasted.
    private var closingEnd = Date.distantPast
    /// The outcome is known, but the closing animation is still playing.
    private var isClosing = false { didSet { stateChanged() } }
    private var updateIsDue = false

    /// - Parameter show: called with the loudness when the pill may have changed, and regularly while it moves.
    init(dictation: DictationController, show: @escaping (PillState, Float) -> Void) {
        self.dictation = dictation
        self.show = show
        dictation.objectWillChange.sink { [weak self] in self?.stateChanged() }.store(in: &changes)
        dictation.events.sink { [weak self] in self?.handle($0) }.store(in: &changes)
    }

    private func handle(_ event: DictationController.Event) {
        switch event {
        case .tick:
            update()
        case .transcriptionStarted:
            setMessage(nil)
            closingEnd = Date(timeIntervalSinceNow: PillMotion.closing)
        case .ended(.pasted):
            setMessage(.pasted)
        case .ended(.copied):
            setMessage(.copied)
        case .ended(.failed(let reason)), .blocked(let reason):
            setMessage(.message(reason))
        case .discarded:
            setMessage(nil)
        }
    }

    private func setMessage(_ newMessage: PillState?) {
        messageTimeout?.cancel()
        let delay = newMessage == nil ? 0 : closingEnd.timeIntervalSinceNow
        isClosing = delay > 0
        message = isClosing ? nil : newMessage
        guard let newMessage else { return }
        messageTimeout = Task {
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                isClosing = false
                message = newMessage
            }
            try? await Task.sleep(for: Self.duration(of: newMessage))
            if !Task.isCancelled { message = nil }
        }
    }

    private static func duration(of message: PillState) -> Duration {
        switch message {
        case .pasted: pastedDuration
        case .copied: copiedDuration
        default: messageDuration
        }
    }

    private func stateChanged() {
        // Several changes in a row, such as from recording to transcribing, are one change for the pill.
        // Otherwise it would start to disappear in between.
        guard !updateIsDue else { return }
        updateIsDue = true
        Task {
            updateIsDue = false
            update()
        }
    }

    private func update() { show(state, dictation.level) }

    private var state: PillState {
        // Wait until it is certain, so that normal shortcuts with the key do not flash the pill.
        if let session = dictation.session, session.isCertain {
            if let reason = session.blockedReason { return .message(reason) }
            return .listening(
                finishKey: session.isHandsFree ? session.shortcut : nil, time: Self.time(after: session.duration),
                text: dictation.liveText)
        }
        if let message { return message }
        return dictation.isTranscribing || isClosing ? .transcribing : .hidden
    }

    static func time(after duration: TimeInterval) -> PillState.Time? {
        let remaining = DictationSession.maximumDuration - duration
        if remaining <= countdownLength { return .remaining(max(0, Int(remaining.rounded(.up)))) }
        return duration >= elapsedDelay ? .elapsed(Int(duration)) : nil
    }
}
