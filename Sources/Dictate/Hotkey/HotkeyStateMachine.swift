import Foundation

/// Decides what a sequence of key events means: a hold, a double tap, or a normal shortcut.
///
/// Times are inputs, in seconds from any fixed point, so this can be tested without a keyboard.
struct HotkeyStateMachine {
    enum Input { case down, up, otherInput, escape }

    enum Output {
        /// Start recording. It may still turn out to be a tap or a shortcut.
        /// With `needsDoubleTap`, this is only the second press.
        case pressed
        /// The double tap is complete. The recording that began on its second press continues.
        case handsFreeStarted
        /// Transcribe what was recorded.
        case finished
        /// Discard the recording: it was a tap or a shortcut.
        case cancelled
        /// Esc: discard the recording and any transcription in progress.
        case escaped
    }

    private enum State {
        case idle
        case held(since: TimeInterval, isSecondTap: Bool)
        case waitingForSecondTap(since: TimeInterval)
        case handsFree
        /// The dictate key is down during hands-free: either the finishing tap or a shortcut.
        case handsFreePressed(since: TimeInterval)
    }

    /// Shorter holds are taps.
    static let minimumHold: TimeInterval = 0.3
    static let maximumTapGap: TimeInterval = 0.4

    /// When off, a double tap is just two taps.
    var allowsHandsFree = true
    /// For a key that is used in shortcuts all day: a single press does nothing, not even start the microphone.
    var needsDoubleTap = false
    private var state = State.idle

    mutating func reset() { state = .idle }

    mutating func handle(_ input: Input, at time: TimeInterval) -> Output? {
        if input == .escape {
            state = .idle
            return .escaped
        }
        switch (state, input) {
        case (.idle, .down):
            state = .held(since: time, isSecondTap: false)
            return needsDoubleTap ? nil : .pressed
        case (.waitingForSecondTap(let since), .down):
            let isSecondTap = (allowsHandsFree || needsDoubleTap) && time - since < Self.maximumTapGap
            state = .held(since: time, isSecondTap: isSecondTap)
            return needsDoubleTap && !isSecondTap ? nil : .pressed
        case (.waitingForSecondTap, .otherInput):
            state = .idle
            return nil

        case (.held(let since, let isSecondTap), .up):
            if time - since >= Self.minimumHold {
                state = .idle
                return needsDoubleTap && !isSecondTap ? nil : .finished
            }
            if isSecondTap {
                state = .handsFree
                return .handsFreeStarted
            }
            state = .waitingForSecondTap(since: time)
            return needsDoubleTap ? nil : .cancelled
        case (.held(_, let isSecondTap), .otherInput):
            state = .idle
            return needsDoubleTap && !isSecondTap ? nil : .cancelled

        case (.handsFree, .down):
            state = .handsFreePressed(since: time)
            return nil
        case (.handsFreePressed(let since), .up):
            // Such a key is also held for other reasons, for example to scroll or to think about a shortcut.
            if needsDoubleTap, time - since >= Self.minimumHold {
                state = .handsFree
                return nil
            }
            state = .idle
            return .finished
        case (.handsFreePressed, .otherInput):
            state = .handsFree
            return nil

        default:
            return nil
        }
    }
}
