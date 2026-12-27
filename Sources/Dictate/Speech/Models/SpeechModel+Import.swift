import FluidAudio
import Foundation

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
            case .doesNotLoad(let model, let reason): "\(model.name) is damaged and was not installed: \(reason)"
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
        // Something else may be using the folder by now, such as an import that replaced this download.
        try Task.checkCancellation()
        if files.fileExists(atPath: destination.path) { try files.removeItem(at: destination) }
        try files.moveItem(at: copy, to: destination)
    }
}
