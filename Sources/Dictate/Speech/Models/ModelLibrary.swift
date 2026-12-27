import Combine
import Foundation

/// Loads, imports and deletes the speech models.
@MainActor
final class ModelLibrary: ObservableObject {
    /// The custom words model has its own state, in `CustomWordCorrector`.
    @Published private(set) var transcriptionState = ModelState.loading(nil)

    private let transcriber: Transcriber
    private let corrector: CustomWordCorrector
    private var loading: Task<Void, Never>?

    init(transcriber: Transcriber, corrector: CustomWordCorrector) {
        self.transcriber = transcriber
        self.corrector = corrector
    }

    func state(of model: SpeechModel) -> ModelState {
        switch model {
        case .transcription: transcriptionState
        case .customWords: corrector.modelState
        }
    }

    func loadTranscription() {
        // A download that is still trying must not report its failure after an import has worked.
        loading?.cancel()
        transcriptionState = .loading(nil)
        loading = Task {
            do {
                try await transcriber.load { fraction in
                    Task { @MainActor in
                        guard case .loading = self.transcriptionState else { return }
                        self.transcriptionState = .loading(fraction)
                    }
                }
                if !Task.isCancelled { transcriptionState = .ready }
            } catch {
                if !Task.isCancelled { transcriptionState = .failed(error.localizedDescription) }
            }
        }
    }

    func download(_ model: SpeechModel) {
        switch model {
        case .transcription: loadTranscription()
        case .customWords: corrector.download()
        }
    }

    func reload(_ model: SpeechModel) {
        switch model {
        case .transcription:
            loadTranscription()
        case .customWords:
            corrector.unload()
            corrector.reload()
        }
    }

    func delete(_ model: SpeechModel) async throws {
        switch model {
        case .transcription:
            loading?.cancel()
            await transcriber.unload()
            transcriptionState = .failed("Not installed")
        case .customWords:
            corrector.unload()
        }
        try model.delete()
    }

    /// Imports every complete model in a folder.
    /// - Returns: what happened, for the settings window.
    func importModels(from folder: URL) async -> String {
        let contents = SpeechModel.find(in: folder)
        var report: [String] = []
        for model in SpeechModel.allCases {
            if let source = contents.complete[model] {
                // Stop a download, which writes to the same folder.
                switch model {
                case .transcription: loading?.cancel()
                case .customWords: corrector.unload()
                }
                defer { reload(model) }
                do {
                    try await model.install(from: source, to: model.downloadFolder)
                    report.append("\(model.name) imported.")
                } catch {
                    report.append(error.localizedDescription)
                }
            } else if let missing = contents.missing[model] {
                report.append("\(model.name) was not imported. Missing:\n" + missing.joined(separator: "\n"))
            }
        }
        guard report.isEmpty else { return report.joined(separator: "\n\n") }
        let expected = SpeechModel.allCases.map { "\($0.name):\n" + $0.requiredFiles.joined(separator: "\n") }
        return "No model found in “\(folder.lastPathComponent)”.\n\n" + expected.joined(separator: "\n\n")
    }
}
