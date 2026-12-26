import Foundation
import NaturalLanguage

/// A word the speech model gets wrong, such as a product name.
struct CustomWord: Codable, Equatable, Sendable {
    /// The second speech model ignores anything shorter.
    static let minimumLength = 3

    var word: String
    /// "Sounds like": other spellings to look for.
    var aliases: [String] = []
    /// Ordinary words that must never become this one.
    var neverReplace: [String] = []

    var isLongEnough: Bool { word.count >= Self.minimumLength }

    init(word: String, aliases: [String] = [], neverReplace: [String] = []) {
        self.word = word.trimmingCharacters(in: .whitespacesAndNewlines)
        self.aliases = Self.cleaned(aliases)
        self.neverReplace = Self.cleaned(neverReplace)
    }

    /// Only the word is required, so that the file is easy to write by hand.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            word: try container.decode(String.self, forKey: .word),
            aliases: try container.decodeIfPresent([String].self, forKey: .aliases) ?? [],
            neverReplace: try container.decodeIfPresent([String].self, forKey: .neverReplace) ?? [])
    }

    func isSameWord(as other: CustomWord) -> Bool {
        word.caseInsensitiveCompare(other.word) == .orderedSame
    }

    private static func cleaned(_ texts: [String]) -> [String] {
        texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}

// MARK: The list as a file

extension [CustomWord] {
    static func load(from url: URL) throws -> [CustomWord] {
        try JSONDecoder().decode([CustomWord].self, from: Data(contentsOf: url))
    }

    func save(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    /// Adds words from another list. A word in both lists takes the new entry.
    /// - Returns: words that were left out because they are too short.
    mutating func merge(_ others: [CustomWord]) -> [String] {
        for new in others where new.isLongEnough {
            if let index = firstIndex(where: new.isSameWord) {
                self[index] = new
            } else {
                append(new)
            }
        }
        return others.filter { !$0.isLongEnough }.map(\.word)
    }
}

// MARK: Languages other than English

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
