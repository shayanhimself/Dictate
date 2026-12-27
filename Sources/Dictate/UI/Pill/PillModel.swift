import SwiftUI

/// How loud the voice is. Separate from `PillModel`, because it changes many times a second
/// and must not redraw the whole pill.
@MainActor
final class VoiceLevel: ObservableObject {
    /// Newest first, each from 0 to 1.
    @Published private(set) var recent = [Float](repeating: 0, count: 3)

    func add(_ level: Float) {
        // Fall gradually, because loudness arrives less often than the bars are drawn.
        let next = [max(level, recent[0] * 0.8)] + recent.dropLast()
        if next != recent { recent = next }
    }

    func reset() { recent = recent.map { _ in 0 } }
}

/// What the pill shows, and its size.
@MainActor
final class PillModel: ObservableObject {
    static let width: CGFloat = 400
    static let height: CGFloat = 44
    static let noteHeight: CGFloat = 36
    /// Space around the text on the left, and at both edges where it fades out.
    static let textInset: CGFloat = 18
    static let font = NSFont.systemFont(ofSize: 14)

    /// The last state that was not hidden, so that the pill keeps its content while it leaves.
    @Published private(set) var state = PillState.hidden
    @Published private(set) var isLeaving = false
    @Published private(set) var size = CGSize(width: height, height: height)
    @Published private(set) var line = LiveLine()
    /// Counts how often the pill has appeared.
    @Published private(set) var appearance = 0
    /// Counts how often a recording has ended. Each one plays the halo.
    @Published private(set) var releases = 0

    let voice = VoiceLevel()
    var reduceMotion = false
    private var shownText: [String] = []

    func show(_ newState: PillState, level: Float) {
        let isNew = state == .hidden || isLeaving
        if isNew {
            appearance += 1
            releases = 0
            isLeaving = false
        }
        if case .listening(_, let time, let text) = newState {
            if isNew || !state.isListening { startLine() }
            voice.add(level)
            let visibleWidth = Self.width - Self.trailingSpace(for: time) - 2 * Self.textInset
            if (text ?? []) != shownText || visibleWidth != lineWidth {
                shownText = text ?? []
                lineWidth = visibleWidth
                line.update(
                    shownText, visibleWidth: visibleWidth, spaceWidth: Self.spaceWidth,
                    at: Date.timeIntervalSinceReferenceDate, animated: !reduceMotion, measure: Self.width(of:))
            }
        } else if newState == .transcribing {
            if isNew { startLine() }
            if !isNew, state.isListening { releases += 1 }
        }
        guard newState != state || isNew else { return }
        state = newState
        size = size(for: newState)
    }

    func leave() { isLeaving = true }

    func remove() {
        state = .hidden
        isLeaving = false
    }

    private var lineWidth: CGFloat = 0

    private func startLine() {
        line = LiveLine()
        shownText = []
        voice.reset()
    }

    // MARK: Size

    /// The circle with the voice bars, and the time next to it.
    static func trailingSpace(for time: PillState.Time?) -> CGFloat {
        switch time {
        case nil: height
        case .elapsed: 92
        case .remaining: 116
        }
    }

    private func size(for state: PillState) -> CGSize {
        switch state {
        case .hidden:
            return CGSize(width: Self.height, height: Self.height)
        case .listening(let finishKey, let time, let text):
            let showsHint = finishKey != nil && line.words.isEmpty
            var width = Self.trailingSpace(for: time)
            if !line.words.isEmpty || (text != nil && showsHint) {
                width = Self.width
            } else if let finishKey {
                width += Self.textInset + Self.width(of: Self.hint(for: finishKey)) + 8
            } else if time != nil {
                width += 8
            }
            return CGSize(width: width, height: Self.height)
        case .transcribing:
            return CGSize(width: line.words.isEmpty ? Self.height : Self.width, height: Self.height)
        case .pasted, .copied, .message:
            let content = NSHostingController(rootView: PillNote(state: state))
            let ideal = content.sizeThatFits(in: CGSize(width: 10_000, height: Self.noteHeight)).width
            return CGSize(width: min(Self.width, ideal.rounded(.up) + 32), height: Self.noteHeight)
        }
    }

    static func hint(for key: DictateKey) -> String { "Tap \(key.name) to finish" }

    private static let spaceWidth = width(of: " ")

    private static func width(of text: String) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }
}
