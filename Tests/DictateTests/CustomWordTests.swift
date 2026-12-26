import Foundation
import Testing

@testable import Dictate

@Suite struct CustomWordTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var file: URL { folder.appendingPathComponent("words.json") }

    @Test func onlyTheWordIsRequiredInTheFile() throws {
        let json = #"[{"word": "Vitest"}, {"word": "Qwen", "aliases": ["kwen", " "], "neverReplace": ["queen"]}]"#
        let words = try JSONDecoder().decode([CustomWord].self, from: Data(json.utf8))
        #expect(words == [CustomWord(word: "Vitest"), CustomWord(word: "Qwen", aliases: ["kwen"], neverReplace: ["queen"])])
    }

    @Test func listSurvivesSaving() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let words = [CustomWord(word: "Qwen", aliases: ["kwen"], neverReplace: ["queen"])]
        try words.save(to: file)
        #expect(try [CustomWord].load(from: file) == words)
    }

    @Test func mergeReplacesTheSameWordAndReportsShortOnes() {
        var words = [CustomWord(word: "Qwen"), CustomWord(word: "Vitest")]
        let tooShort = words.merge([
            CustomWord(word: "qwen", aliases: ["kwen"]), CustomWord(word: "Go"), CustomWord(word: "Zustand"),
        ])
        #expect(tooShort == ["Go"])
        #expect(words.map(\.word) == ["qwen", "Vitest", "Zustand"])
        #expect(words[0].aliases == ["kwen"])
    }

    @Test func aliasesAreReplacedAsWholeWords() {
        let words = [
            CustomWord(word: "Supabase", aliases: ["super base", "super"]), CustomWord(word: "C++", aliases: ["c plus"]),
        ]
        #expect(words.replacingAliases(in: "Öffne Super Base, supermarkt und c plus.") == "Öffne Supabase, supermarkt und C++.")
    }

    @Test func protectedWordsAreNotReplaced() {
        let words = [CustomWord(word: "Qwen", aliases: ["queen", "kwen"], neverReplace: ["Queen"])]
        #expect(words.replacingAliases(in: "Die Queen und kwen") == "Die Queen und Qwen")
    }

    @Test func onlyClearlyForeignTextIsNotEnglish() {
        for text in ["Zest and", "Supa base", "Use Zustand", "Queen", "", "Open the queen model in LM studio"] {
            #expect(!text.isClearlyNotEnglish, "\(text)")
        }
        for text in ["Bitte öffne die Datei", "Ouvre le fichier", "Gebruik supa base voor de database"] {
            #expect(text.isClearlyNotEnglish, "\(text)")
        }
    }

    @Test func score() {
        var score = CustomWordsScore()
        let words = [CustomWord(word: "Qwen"), CustomWord(word: "Vitest")]
        score.add(words: words, spoken: "Run Qwen in Vitest", heard: "Run when in Vitist", corrected: "Run when in Vitest")
        #expect(score == CustomWordsScore(misheard: 2, fixed: 1, wrongChanges: 0))
        score.add(words: words, spoken: "The queen", heard: "The queen", corrected: "The Qwen")
        score.add(words: words, spoken: "Run Vitest", heard: "Run Vitest", corrected: "Run")
        #expect(score == CustomWordsScore(misheard: 2, fixed: 1, wrongChanges: 2))
    }
}

@MainActor @Suite struct CustomWordsTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    @Test func emptyListNeedsNoModel() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let customWords = CustomWords(file: folder.appendingPathComponent("words.json"))
        customWords.start()
        #expect(customWords.modelState == .off)
        let transcript = Transcript(text: "Zest and", timings: [], samples: [])
        #expect(await customWords.correct(transcript) == "Zest and")
    }

    /// Runs with a word list in its own folder. The words are too short to need the model.
    private func withFile(_ json: String, _ body: (CustomWords, URL) async throws -> Void) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("words.json")
        try Data(json.utf8).write(to: file)
        let customWords = CustomWords(file: file)
        customWords.start()
        try await body(customWords, file)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(50)) }
        #expect(condition())
    }

    @Test func followsChangesToTheFile() async throws {
        try await withFile(#"[{"word": "Go"}]"#) { customWords, file in
            #expect(customWords.words.map(\.word) == ["Go"])
            // Replaced, as most editors do.
            try Data(#"[{"word": "Go"}, {"word": "C#"}]"#.utf8).write(to: file, options: .atomic)
            try await waitUntil { customWords.words.map(\.word) == ["Go", "C#"] }
            // Changed in place.
            try Data(#"[{"word": "C#"}]"#.utf8).write(to: file)
            try await waitUntil { customWords.words.map(\.word) == ["C#"] }
            // A mistake keeps the last good list, until it is corrected.
            try Data(#"[{"word": "F#" "aliases": []}]"#.utf8).write(to: file, options: .atomic)
            try await waitUntil { customWords.fileProblem != nil }
            #expect(customWords.words.map(\.word) == ["C#"])
            try Data(#"[{"word": "F#"}]"#.utf8).write(to: file, options: .atomic)
            try await waitUntil { customWords.fileProblem == nil && customWords.words.map(\.word) == ["F#"] }
            try FileManager.default.removeItem(at: file)
            try await waitUntil { customWords.words.isEmpty }
        }
    }

    @Test func changeKeepsWhatAnotherAppJustWrote() async throws {
        try await withFile("[]") { customWords, file in
            try Data(#"[{"word": "Go"}]"#.utf8).write(to: file)
            // At once, before the change is noticed.
            customWords.change { $0.append(CustomWord(word: "C#")) }
            try #expect([CustomWord].load(from: file).map(\.word) == ["Go", "C#"])
        }
    }

    @Test func unreadableFileIsKept() async throws {
        try await withFile("[{") { customWords, file in
            #expect(customWords.fileProblem != nil)
            try #expect(Data(contentsOf: file) == Data("[{".utf8))
            customWords.change { $0.append(CustomWord(word: "Go")) }
            #expect(customWords.fileProblem == nil)
            try #expect([CustomWord].load(from: file).map(\.word) == ["Go"])
            let copy = file.deletingLastPathComponent().appendingPathComponent("words.unreadable.json")
            try #expect(Data(contentsOf: copy) == Data("[{".utf8))
        }
    }
}
