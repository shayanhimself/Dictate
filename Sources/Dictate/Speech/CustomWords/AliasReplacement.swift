import Foundation
import NaturalLanguage

extension [CustomWord] {
    /// Replaces the "sounds like" spellings exactly as written, ignoring case.
    /// For languages that the second speech model does not know.
    func replacingAliases(in text: String) -> String {
        var words: [String: String] = [:]
        for entry in self {
            for alias in entry.aliases where !entry.neverReplace.contains(where: { alias.containsWords($0) }) {
                words[alias.lowercased()] = entry.word
            }
        }
        guard !words.isEmpty else { return text }
        // Longest first, so that "super base" wins over "super".
        let pattern = words.keys.sorted { $0.count > $1.count }.map(String.wholeWordPattern).joined(separator: "|")
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return text }
        var result = text
        // Backwards, so that earlier ranges stay valid.
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: text), let word = words[text[range].lowercased()],
                let target = Range(match.range, in: result)
            else { continue }
            result.replaceSubrange(target, with: word)
        }
        return result
    }
}

extension String {
    /// Short or mixed text counts as English unless another language is clear.
    var isClearlyNotEnglish: Bool {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [
            .bulgarian, .croatian, .czech, .danish, .dutch, .english, .finnish, .french, .german, .greek, .hungarian,
            .italian, .polish, .portuguese, .romanian, .russian, .slovak, .spanish, .swedish, .ukrainian,
        ]
        recognizer.processString(self)
        guard let (language, probability) = recognizer.languageHypotheses(withMaximum: 1).first else { return false }
        return language != .english && probability >= 0.6
    }

    static func wholeWordPattern(_ text: String) -> String {
        #"(?<![\p{L}\p{N}])"# + NSRegularExpression.escapedPattern(for: text) + #"(?![\p{L}\p{N}])"#
    }

    func containsWords(_ words: String) -> Bool {
        range(of: Self.wholeWordPattern(words), options: [.regularExpression, .caseInsensitive]) != nil
    }
}
