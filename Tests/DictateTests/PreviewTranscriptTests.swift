import Testing

@testable import Dictate

@Suite struct PreviewTranscriptTests {
    /// One numbered word a second.
    private func words(_ range: Range<Int>) -> [PreviewWord] {
        range.map { PreviewWord(text: "w\($0)", start: Double($0)) }
    }

    @Test func latestUpdateReplacesTheLastWords() {
        var transcript = PreviewTranscript()
        _ = transcript.update(words(0..<2), end: 2)
        _ = transcript.update(words(0..<1) + [PreviewWord(text: "new", start: 1)] + words(2..<3), end: 3)
        #expect(transcript.text == ["w0", "new", "w2"])
    }

    @Test func tenMinutesKeepEveryWordWithoutReadingItAll() {
        var transcript = PreviewTranscript()
        for end in 1...600 {
            #expect(Double(end) - transcript.readStart <= 61)
            _ = transcript.update(words(Int(transcript.readStart.rounded(.up))..<end), end: Double(end))
        }
        #expect(transcript.text == words(0..<600).map(\.text))
    }

    @Test func textStaysDuringALongPause() {
        var transcript = PreviewTranscript()
        for end in 1...200 {
            let heard = words(0..<10).filter { $0.start >= transcript.readStart }
            _ = transcript.update(heard, end: Double(end))
        }
        #expect(transcript.text == words(0..<10).map(\.text))
    }

    @Test func newMicrophoneContinuesTheText() {
        var transcript = PreviewTranscript()
        _ = transcript.update(words(0..<2), end: 2)
        transcript.startNewSegment()
        #expect(transcript.readStart == 0)
        _ = transcript.update(words(5..<6), end: 6)
        #expect(transcript.text == ["w0", "w1", "w5"])
    }
}
