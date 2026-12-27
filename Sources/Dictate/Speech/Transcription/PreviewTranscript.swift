import Foundation

struct PreviewWord: Equatable, Sendable {
    let text: String
    /// Seconds from the start of the audio segment.
    let start: TimeInterval
}

/// Turns repeated transcriptions of a growing recording into text that only changes at the end.
///
/// Each update re-reads at most `maximumLength` of audio, because FluidAudio can no longer reuse
/// its work beyond about 7 minutes, and one update would then take longer than a second.
/// Words before `cut` are fixed and never read again.
struct PreviewTranscript {
    private static let maximumLength: TimeInterval = 60
    /// After a cut, this much audio is still re-read. The cut goes in the longest pause near here.
    private static let keptLength: ClosedRange<TimeInterval> = 15...35
    /// Audio before the cut that the model hears for context.
    private static let context: TimeInterval = 2

    /// Every word so far. The last few may still change.
    var text: [String] { fixedWords + words.map(\.text) }

    private var fixedWords: [String] = []
    private var words: [PreviewWord] = []
    private var cut: TimeInterval = 0

    /// Where the next update should start reading.
    var readStart: TimeInterval { max(0, cut - Self.context) }

    /// - Parameter end: the end of the audio that was read.
    /// - Returns: whether `readStart` has moved.
    mutating func update(_ latest: [PreviewWord], end: TimeInterval) -> Bool {
        let latest = latest.filter { $0.start >= cut }
        // An empty result after real words is a glitch, so keep what is shown.
        guard !latest.isEmpty || words.isEmpty else { return false }
        words = latest

        guard end - readStart > Self.maximumLength else { return false }
        moveCut(end: end)
        return true
    }

    /// The microphone changed, so times start again from zero.
    mutating func startNewSegment() {
        fixedWords += words.map(\.text)
        words = []
        cut = 0
    }

    private mutating func moveCut(end: TimeInterval) {
        let range = (end - Self.keptLength.upperBound)...(end - Self.keptLength.lowerBound)
        let pauses = zip(words, words.dropFirst()).filter { range.contains($0.start) && range.contains($1.start) }
        if let longest = pauses.max(by: { $0.1.start - $0.0.start < $1.1.start - $1.0.start }) {
            // Closer to the later word, because only starts are known and the earlier word takes time.
            cut = longest.0.start + (longest.1.start - longest.0.start) * 0.75
        } else {
            cut = (range.lowerBound + range.upperBound) / 2
        }
        fixedWords += words.filter { $0.start < cut }.map(\.text)
        words.removeAll { $0.start < cut }
    }
}
