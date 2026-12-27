import Foundation

/// How often the listed words were fixed, missed, or put where they were not spoken.
struct CustomWordsScore: Equatable {
    var misheard = 0
    var fixed = 0
    var wrongChanges = 0

    /// - Parameters:
    ///   - spoken: what was really said.
    ///   - heard: the transcript before correction.
    mutating func add(words: [CustomWord], spoken: String, heard: String, corrected: String) {
        for word in words.map(\.word) {
            let (spoken, heard, corrected) = (spoken.count(of: word), heard.count(of: word), corrected.count(of: word))
            let missing = max(0, spoken - heard)
            let stillMissing = max(0, spoken - corrected)
            misheard += missing
            fixed += max(0, missing - stillMissing)
            // Added where it was not spoken, or lost although it was heard correctly.
            wrongChanges += max(0, corrected - max(spoken, heard)) + max(0, stillMissing - missing)
        }
    }
}

extension String {
    fileprivate func count(of word: String) -> Int {
        var count = 0
        var rest = self[...]
        while let range = rest.range(
            of: Self.wholeWordPattern(word), options: [.regularExpression, .caseInsensitive])
        {
            count += 1
            rest = rest[range.upperBound...]
        }
        return count
    }
}
