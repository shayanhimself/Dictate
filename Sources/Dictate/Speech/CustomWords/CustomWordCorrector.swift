import Combine
import FluidAudio
import Foundation

/// The second speech model, which corrects a transcript with the user's word list.
///
/// With an empty list the model is never downloaded or loaded.
@MainActor
final class CustomWordCorrector: ObservableObject {
    /// `off` if the list is empty.
    @Published private(set) var modelState = ModelState.off

    private let list: CustomWordList
    private var listChanges: AnyCancellable?
    private var modelsTask: Task<CtcModels, any Error>?
    private var session: VocabularyBoostingSession?
    /// Goes up whenever earlier loading work no longer matters.
    private var generation = 0

    init(list: CustomWordList) {
        self.list = list
        // The new words arrive just before `list.words` changes, so use the ones given.
        listChanges = list.$words.dropFirst().sink { [weak self] in self?.prepare(for: $0) }
    }

    // MARK: The model

    /// Prepares the model for the current list, or lets go of it if the list is empty.
    func reload() { prepare(for: list.words) }

    private func prepare(for words: [CustomWord]) {
        generation += 1
        let current = generation
        let usable = words.filter(\.isLongEnough)
        guard !usable.isEmpty else {
            unload()
            return
        }
        // Until the new list is ready, keep using the one before.
        if session == nil { modelState = .loading(nil) }
        let task = sharedModelsTask()
        Task {
            do {
                let models = try await task.value
                guard current == generation else { return }
                let session = try await Self.makeSession(usable, models: models)
                guard current == generation else { return }
                self.session = session
                modelState = .ready
            } catch {
                guard current == generation else { return }
                unload()
                modelState = .failed(error.localizedDescription)
            }
        }
    }

    /// Downloads the model. With an empty list it is not kept in memory.
    func download() {
        guard !list.words.contains(where: \.isLongEnough) else { return reload() }
        unload()
        let current = generation
        modelState = .loading(nil)
        // If a word is added before this is done, `prepare` carries on with the same task.
        let task = sharedModelsTask()
        Task {
            do {
                _ = try await task.value
                if current == generation { unload() }
            } catch {
                guard current == generation else { return }
                unload()
                modelState = .failed(error.localizedDescription)
            }
        }
    }

    private func sharedModelsTask() -> Task<CtcModels, any Error> {
        if let modelsTask { return modelsTask }
        let task = Task { [weak self] in
            try await Self.loadModels { fraction in
                Task { @MainActor in
                    guard let self, case .loading = self.modelState else { return }
                    self.modelState = .loading(fraction)
                }
            }
        }
        modelsTask = task
        return task
    }

    /// Lets go of the model's files, so that they can be replaced or deleted.
    func unload() {
        generation += 1
        modelsTask?.cancel()
        modelsTask = nil
        session = nil
        modelState = .off
    }

    /// Uses the model on this Mac if there is one; otherwise downloads it.
    nonisolated static func loadModels(
        progress: @escaping @Sendable (Double?) -> Void = { _ in }
    ) async throws -> CtcModels {
        let folder = try await SpeechModel.customWords.installedOrDownloadedFolder(progress: progress)
        return try await CtcModels.loadDirect(from: folder)
    }

    nonisolated static func makeSession(
        _ words: [CustomWord], models: CtcModels
    ) async throws -> VocabularyBoostingSession {
        let terms = words.map {
            CustomVocabularyTerm(text: $0.word, aliases: $0.aliases, neverReplace: $0.neverReplace)
        }
        // The default thresholds fixed the most words in tests; see specs/04.
        return try await VocabularyBoostingSession(
            vocabulary: CustomVocabularyContext(terms: terms), ctcModels: models)
    }

    // MARK: Correcting

    /// Returns the text unchanged if the list is empty or the model is not ready.
    func correct(_ transcript: Transcript) async -> String {
        await Self.correct(transcript, words: list.words, session: session)
    }

    nonisolated static func correct(
        _ transcript: Transcript, words: [CustomWord], session: VocabularyBoostingSession?
    ) async -> String {
        guard !words.isEmpty, !transcript.text.isEmpty else { return transcript.text }
        // The second model only knows English.
        if transcript.text.isClearlyNotEnglish { return words.replacingAliases(in: transcript.text) }
        let output = await session?.rescore(
            text: transcript.text, tokenTimings: transcript.timings, audioSamples: transcript.samples)
        guard let output, output.wasModified else { return transcript.text }
        return output.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
