import Foundation
import Testing

@testable import Dictate

@Suite struct LiveLineTests {
    /// Every letter and space is 10 points wide.
    private func update(_ line: inout LiveLine, _ text: String, at time: TimeInterval, animated: Bool = true) {
        line.update(
            text.split(separator: " ").map(String.init), visibleWidth: 100, spaceWidth: 10, at: time,
            animated: animated, measure: { CGFloat($0.count) * 10 })
    }

    private func opacities(_ line: LiveLine, at time: TimeInterval) -> [Double] {
        line.words.map { $0.opacity(at: time) }
    }

    @Test func wordsFadeInOneAfterAnother() {
        var line = LiveLine()
        update(&line, "one two", at: 10)
        #expect(opacities(line, at: 10) == [0, 0])
        let middle = opacities(line, at: 10.2)
        #expect(middle[0] > middle[1] && middle[1] > 0)
        #expect(opacities(line, at: line.end) == [1, 1])
    }

    @Test func manyWordsAreAllShownBeforeTheNextUpdate() {
        var line = LiveLine()
        update(&line, (0..<40).map { "w\($0)" }.joined(separator: " "), at: 10)
        #expect(line.end < 11)
    }

    @Test func wordsPastTheEdgeDoNotHoldUpTheVisibleOnes() {
        var line = LiveLine()
        update(&line, (10..<50).map { "w\($0)" }.joined(separator: " "), at: 10)
        #expect(line.words.first?.opacity(at: 10) == 1)
        #expect(line.words.last?.opacity(at: 10.6) == 1)
    }

    @Test func onlyNewWordsFadeIn() {
        var line = LiveLine()
        update(&line, "one two", at: 10)
        update(&line, "one two six", at: 20)
        #expect(opacities(line, at: 20) == [1, 1, 0])
    }

    @Test func punctuationAndCapitalsDoNotFadeInAgain() {
        var line = LiveLine()
        update(&line, "one two", at: 10)
        update(&line, "One two.", at: 20)
        #expect(line.text == "One two.")
        #expect(opacities(line, at: 20) == [1, 1])
    }

    @Test func correctedWordFadesInAndLaterWordsMoveOver() {
        var line = LiveLine()
        update(&line, "one two six", at: 10)
        update(&line, "one three six", at: 20)
        #expect(opacities(line, at: 20) == [1, 0, 1])
        #expect(line.words[2].x.position(at: 20) == 80)
        #expect(line.words[2].x.position(at: 21) == 100)
    }

    @Test func wordsCanDisappear() {
        var line = LiveLine()
        update(&line, "one two six", at: 10)
        update(&line, "one", at: 20)
        #expect(line.text == "one")
        update(&line, "", at: 30)
        #expect(line.words.isEmpty)
        #expect(line.scroll.position(at: 31) == 0)
    }

    @Test func lineSlidesOnlyWhenItIsFull() {
        var line = LiveLine()
        update(&line, "one two", at: 10)
        #expect(line.scroll.target == 0)
        update(&line, "one two three", at: 20)
        #expect(line.scroll.position(at: 20) == 0)
        let middle = line.scroll.position(at: 20.2)
        #expect(middle > 0 && middle < 30)
        #expect(line.scroll.position(at: 21) == 30)
    }

    @Test func slideContinuesFromWhereItIs() {
        var line = LiveLine()
        update(&line, "one two three", at: 10)
        let before = line.scroll.position(at: 10.1)
        update(&line, "one two three four", at: 10.1)
        #expect(abs(line.scroll.position(at: 10.1) - before) < 0.001)
    }

    @Test func nothingMovesWithoutAnimation() {
        var line = LiveLine()
        update(&line, "one two three", at: 10, animated: false)
        #expect(opacities(line, at: 10) == [1, 1, 1])
        #expect(line.scroll.position(at: 10) == 30)
        #expect(line.end <= 10)
    }
}
