import FluidAudio
import Foundation

/// What the pill shows while you speak.
struct PreviewText: Equatable, Sendable {
    var settled = ""
    /// The last few words, which may still change.
    var pending = ""

    var isEmpty: Bool { settled.isEmpty && pending.isEmpty }
}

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

    private(set) var text = PreviewText()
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
        // A word is settled once two updates in a row agree on it and everything before it.
        let settledCount = zip(latest, words).prefix { $0.text == $1.text }.count
        words = latest
        text.settled = (fixedWords + words.prefix(settledCount).map(\.text)).joined(separator: " ")
        text.pending = words.dropFirst(settledCount).map(\.text).joined(separator: " ")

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

/// Transcribes a recording about once a second while it is being made.
@MainActor
final class LivePreview {
    private static let interval: Duration = .seconds(1)

    private(set) var text = PreviewText()
    private var task: Task<Void, Never>?

    init(recorder: AudioRecorder, transcriber: Transcriber) {
        task = Task { [weak self] in
            var transcript = PreviewTranscript()
            var segment = 0
            var reuse = BatchWindowReuseContext()
            while true {
                // Waiting after each update, not on a fixed beat, means updates can never pile up.
                try? await Task.sleep(for: Self.interval)
                guard !Task.isCancelled else { return }
                if recorder.currentSegment != segment {
                    segment = recorder.currentSegment
                    transcript.startNewSegment()
                    reuse = BatchWindowReuseContext()
                }
                guard let audio = recorder.audio(inSegment: segment, from: transcript.readStart),
                    let words = try? await transcriber.words(in: audio, reuse: reuse)
                else { continue }
                guard !Task.isCancelled, let self else { return }

                let start = transcript.readStart
                let end = start + Double(audio.samples.count) / audio.sampleRate
                let moved = transcript.update(
                    words.map { PreviewWord(text: $0.text, start: $0.start + start) }, end: end)
                if moved { reuse = BatchWindowReuseContext() }
                self.text = transcript.text
            }
        }
    }

    /// Stops at once, so that the final transcription has the model to itself.
    func stop() { task?.cancel() }
}
