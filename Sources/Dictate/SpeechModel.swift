import FluidAudio
import Foundation

/// A model that Dictate can use, and its files on this Mac.
enum SpeechModel: CaseIterable, Sendable {
    case transcription
    /// Used only when there are custom words.
    case customWords

    var name: String {
        switch self {
        case .transcription: "Parakeet Ultra"
        case .customWords: "Parakeet CTC 110M"
        }
    }

    /// The files it cannot load without. Core ML can crash on an incomplete model instead of
    /// reporting an error, so check these before loading.
    var requiredFiles: [String] {
        let (models, others) =
            switch self {
            case .transcription:
                (["Preprocessor", "Encoder", "Decoder", "JointDecisionv3"], ["parakeet_vocab.json"])
            case .customWords:
                (["MelSpectrogram", "AudioEncoder"], ["vocab.json", "tokenizer.json"])
            }
        let parts = ["coremldata.bin", "model.mil", "weights/weight.bin"]
        return models.flatMap { model in parts.map { "\(model).mlmodelc/\($0)" } } + others
    }

    /// Where FluidAudio downloads it to.
    var downloadFolder: URL {
        switch self {
        case .transcription: AsrModels.defaultCacheDirectory(for: Transcriber.version)
        case .customWords: CtcModels.defaultCacheDirectory(for: .ctc110m)
        }
    }

    /// The copy inside the app, if it was built with `--bundle-model`.
    var bundledFolder: URL? {
        let name =
            switch self {
            case .transcription: "SpeechModel"
            case .customWords: "CustomWordsModel"
            }
        guard let folder = Bundle.main.resourceURL?.appendingPathComponent(name),
            FileManager.default.fileExists(atPath: folder.path)
        else { return nil }
        return folder
    }

    /// The complete copy to use, or `nil` if it has to be downloaded or imported first.
    var installedFolder: URL? {
        bundledFolder ?? (missingFiles(in: downloadFolder).isEmpty ? downloadFolder : nil)
    }

    func missingFiles(in folder: URL) -> [String] {
        requiredFiles.filter { !Self.isComplete(folder.appendingPathComponent($0)) }
    }

    private static func isComplete(_ file: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd(), size > 0 else { return false }
        guard file.pathExtension == "mil" else { return true }
        // A model description that was cut short does not end with its closing brace.
        try? handle.seek(toOffset: size - min(size, 16))
        let end = (try? handle.readToEnd()) ?? Data()
        return String(decoding: end, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("}")
    }

    /// In bytes.
    static func size(of folder: URL) -> Int64 {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey])
        return (files?.allObjects as? [URL] ?? []).reduce(0) { total, file in
            total + Int64((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
    }

    func delete() throws {
        try FileManager.default.removeItem(at: downloadFolder)
    }
}

// MARK: Import from a folder

extension SpeechModel {
    struct FolderContents: Equatable {
        var complete: [SpeechModel: URL] = [:]
        /// The files each incomplete model still needs.
        var missing: [SpeechModel: [String]] = [:]
    }

    enum ImportError: LocalizedError {
        case doesNotLoad(SpeechModel, String)
        var errorDescription: String? {
            switch self {
            case .doesNotLoad(let model, let reason): "\(model.name) is damaged and was not imported: \(reason)"
            }
        }
    }

    /// Looks for models in a folder: a model's own folder, or one that holds several of them.
    static func find(in folder: URL) -> FolderContents {
        let children =
            (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var contents = FolderContents()
        for model in allCases {
            let best = ([folder] + children)
                .map { (folder: $0, missing: model.missingFiles(in: $0)) }
                .min { $0.missing.count < $1.missing.count }
            guard let best, best.missing.count < model.requiredFiles.count else { continue }
            if best.missing.isEmpty {
                contents.complete[model] = best.folder
            } else {
                contents.missing[model] = best.missing
            }
        }
        return contents
    }

    /// Copies a complete model into place. A copy that does not load leaves the installed one untouched.
    @concurrent
    func install(from source: URL, to destination: URL) async throws {
        let files = FileManager.default
        let parent = destination.deletingLastPathComponent()
        try files.createDirectory(at: parent, withIntermediateDirectories: true)
        let copy = parent.appendingPathComponent(".importing-\(UUID().uuidString)")
        defer { try? files.removeItem(at: copy) }
        try files.copyItem(at: source, to: copy)
        do {
            switch self {
            case .transcription: _ = try AsrModels.loadLocal(from: copy, version: Transcriber.version)
            case .customWords: _ = try await CtcModels.loadDirect(from: copy)
            }
        } catch {
            throw ImportError.doesNotLoad(self, error.localizedDescription)
        }
        if files.fileExists(atPath: destination.path) { try files.removeItem(at: destination) }
        try files.moveItem(at: copy, to: destination)
    }
}
