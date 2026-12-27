import Foundation
import Testing

@testable import Dictate

@MainActor @Suite struct CustomWordListTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    /// Runs with a word list in its own folder.
    private func withFile(_ json: String, _ body: (CustomWordList, URL) async throws -> Void) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("words.json")
        try Data(json.utf8).write(to: file)
        let list = CustomWordList(file: file)
        list.start()
        try await body(list, file)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(50)) }
        #expect(condition())
    }

    @Test func followsChangesToTheFile() async throws {
        try await withFile(#"[{"word": "Go"}]"#) { list, file in
            #expect(list.words.map(\.word) == ["Go"])
            // Replaced, as most editors do.
            try Data(#"[{"word": "Go"}, {"word": "C#"}]"#.utf8).write(to: file, options: .atomic)
            try await waitUntil { list.words.map(\.word) == ["Go", "C#"] }
            // Changed in place.
            try Data(#"[{"word": "C#"}]"#.utf8).write(to: file)
            try await waitUntil { list.words.map(\.word) == ["C#"] }
            // A mistake keeps the last good list, until it is corrected.
            try Data(#"[{"word": "F#" "aliases": []}]"#.utf8).write(to: file, options: .atomic)
            try await waitUntil { list.fileProblem != nil }
            #expect(list.words.map(\.word) == ["C#"])
            try Data(#"[{"word": "F#"}]"#.utf8).write(to: file, options: .atomic)
            try await waitUntil { list.fileProblem == nil && list.words.map(\.word) == ["F#"] }
            try FileManager.default.removeItem(at: file)
            try await waitUntil { list.words.isEmpty }
        }
    }

    @Test func changeKeepsWhatAnotherAppJustWrote() async throws {
        try await withFile("[]") { list, file in
            try Data(#"[{"word": "Go"}]"#.utf8).write(to: file)
            // At once, before the change is noticed.
            list.change { $0.append(CustomWord(word: "C#")) }
            try #expect([CustomWord].load(from: file).map(\.word) == ["Go", "C#"])
        }
    }

    @Test func unreadableFileIsKept() async throws {
        try await withFile("[{") { list, file in
            #expect(list.fileProblem != nil)
            try #expect(Data(contentsOf: file) == Data("[{".utf8))
            list.change { $0.append(CustomWord(word: "Go")) }
            #expect(list.fileProblem == nil)
            try #expect([CustomWord].load(from: file).map(\.word) == ["Go"])
            let copy = file.deletingLastPathComponent().appendingPathComponent("words.unreadable.json")
            try #expect(Data(contentsOf: copy) == Data("[{".utf8))
        }
    }
}
