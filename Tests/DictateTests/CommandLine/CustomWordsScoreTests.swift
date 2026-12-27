import Testing

@testable import Dictate

@Suite struct CustomWordsScoreTests {
    @Test func countsFixedAndWrongChanges() {
        var score = CustomWordsScore()
        let words = [CustomWord(word: "Qwen"), CustomWord(word: "Vitest")]
        score.add(words: words, spoken: "Run Qwen in Vitest", heard: "Run when in Vitist", corrected: "Run when in Vitest")
        #expect(score == CustomWordsScore(misheard: 2, fixed: 1, wrongChanges: 0))
        score.add(words: words, spoken: "The queen", heard: "The queen", corrected: "The Qwen")
        score.add(words: words, spoken: "Run Vitest", heard: "Run Vitest", corrected: "Run")
        #expect(score == CustomWordsScore(misheard: 2, fixed: 1, wrongChanges: 2))
    }
}
