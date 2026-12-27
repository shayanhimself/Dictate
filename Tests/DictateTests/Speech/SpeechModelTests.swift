import Foundation
import Testing

@testable import Dictate

@Suite struct SpeechModelTests {
    /// A folder with stand-ins for a model's files.
    private func makeModel(_ model: SpeechModel, in folder: URL, without left: Set<String> = []) throws {
        for path in model.requiredFiles where !left.contains(path) {
            let file = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("{ }\n".utf8).write(to: file)
        }
    }

    private func withFolder(_ body: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(folder)
    }

    @Test func findsAModelsOwnFolder() async throws {
        try await withFolder { folder in
            try makeModel(.customWords, in: folder)
            #expect(SpeechModel.find(in: folder) == .init(complete: [.customWords: folder]))
        }
    }

    @Test func findsModelsInAParentFolderAndNamesWhatIsMissing() async throws {
        try await withFolder { folder in
            let left = "Encoder.mlmodelc/weights/weight.bin"
            try makeModel(.transcription, in: folder.appendingPathComponent("a"), without: [left])
            try makeModel(.customWords, in: folder.appendingPathComponent("b"))
            let contents = SpeechModel.find(in: folder)
            #expect(contents.missing == [.transcription: [left]])
            #expect(contents.complete[.customWords]?.lastPathComponent == "b")
        }
    }

    @Test func emptyAndCutShortFilesAreMissing() async throws {
        try await withFolder { folder in
            try makeModel(.customWords, in: folder)
            try Data().write(to: folder.appendingPathComponent("vocab.json"))
            try Data("{ ".utf8).write(to: folder.appendingPathComponent("AudioEncoder.mlmodelc/model.mil"))
            #expect(SpeechModel.customWords.missingFiles(in: folder) == ["AudioEncoder.mlmodelc/model.mil", "vocab.json"])
        }
    }

    @Test func unrelatedFolderHasNoModel() async throws {
        try await withFolder { folder in
            #expect(SpeechModel.find(in: folder) == .init())
        }
    }

    @Test func damagedModelLeavesTheInstalledOneAlone() async throws {
        try await withFolder { folder in
            let source = folder.appendingPathComponent("source")
            let installed = folder.appendingPathComponent("installed/model")
            try FileManager.default.createDirectory(at: installed, withIntermediateDirectories: true)
            try Data("old".utf8).write(to: installed.appendingPathComponent("file"))
            try makeModel(.transcription, in: source)
            await #expect(throws: SpeechModel.ImportError.self) {
                try await SpeechModel.transcription.install(from: source, to: installed)
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath: installed.path) == ["file"])
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path + "/installed") == ["model"])
        }
    }
}
