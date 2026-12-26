import Testing

@testable import Dictate

@Suite struct PreviewTranscriptTests {
    /// One numbered word a second.
    private func words(_ range: Range<Int>) -> [PreviewWord] {
        range.map { PreviewWord(text: "w\($0)", start: Double($0)) }
    }

    @Test func wordsSettleOnceTwoUpdatesAgree() {
        var transcript = PreviewTranscript()
        _ = transcript.update(words(0..<2), end: 2)
        #expect(transcript.text == PreviewText(settled: "", pending: "w0 w1"))
        _ = transcript.update(words(0..<3), end: 3)
        #expect(transcript.text == PreviewText(settled: "w0 w1", pending: "w2"))
        _ = transcript.update(words(0..<3), end: 4)
        #expect(transcript.text == PreviewText(settled: "w0 w1 w2", pending: ""))
    }

    @Test func tenMinutesKeepEveryWordWithoutReadingItAll() {
        var transcript = PreviewTranscript()
        for end in 1...600 {
            #expect(Double(end) - transcript.readStart <= 61)
            _ = transcript.update(words(Int(transcript.readStart.rounded(.up))..<end), end: Double(end))
        }
        let shown = transcript.text.settled + " " + transcript.text.pending
        #expect(shown == words(0..<600).map(\.text).joined(separator: " "))
    }

    @Test func textStaysDuringALongPause() {
        var transcript = PreviewTranscript()
        for end in 1...200 {
            let heard = words(0..<10).filter { $0.start >= transcript.readStart }
            _ = transcript.update(heard, end: Double(end))
        }
        #expect(transcript.text.settled == words(0..<10).map(\.text).joined(separator: " "))
    }

    @Test func newMicrophoneContinuesTheText() {
        var transcript = PreviewTranscript()
        _ = transcript.update(words(0..<2), end: 2)
        transcript.startNewSegment()
        #expect(transcript.readStart == 0)
        _ = transcript.update(words(5..<6), end: 6)
        #expect(transcript.text == PreviewText(settled: "w0 w1", pending: "w5"))
    }
}
