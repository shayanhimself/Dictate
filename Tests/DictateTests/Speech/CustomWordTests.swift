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
}
