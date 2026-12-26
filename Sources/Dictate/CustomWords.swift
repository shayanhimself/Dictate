import FluidAudio
import Foundation

/// The user's word list, and the second speech model that corrects a transcript with it.
///
/// With an empty list the model is never downloaded or loaded.
@MainActor
final class CustomWords: ObservableObject {
    enum ModelState: Equatable {
        /// Not needed, because the list is empty.
        case off
        case loading(Double?), ready, failed(String)
    }

    static let defaultFile = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Dictate/words.json")

    @Published private(set) var words: [CustomWord] = []
    @Published private(set) var modelState = ModelState.off
    /// Why the list could not be read or saved.
    @Published private(set) var fileProblem: String?

    private let file: URL
    private var watcher: FolderWatcher?
    private var isFileUnreadable = false
    private var modelsTask: Task<CtcModels, any Error>?
    private var session: VocabularyBoostingSession?
    /// Goes up whenever earlier loading work no longer matters.
    private var generation = 0

    init(file: URL = defaultFile) { self.file = file }

    // MARK: The list

    /// Reads the list, prepares the model if there are words, and follows later changes to the file.
    func start() {
        readFile()
        let folder = file.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        watcher = FolderWatcher(folder) { [weak self] in self?.readFile() }
    }

    /// Changes the list, saves it and uses it from the next dictation on.
    func change(_ edit: (inout [CustomWord]) -> Void) {
        // Start from the file, which another app may have changed a moment ago.
        readFile()
        var newWords = words
        edit(&newWords)
        guard newWords != words else { return }
        words = newWords
        do {
            if isFileUnreadable { try keepUnreadableFile() }
            try words.save(to: file)
            isFileUnreadable = false
            fileProblem = nil
        } catch {
            fileProblem = "Could not save your words: \(error.localizedDescription)"
        }
        reload()
    }

    /// Uses what is in the file. If it cannot be read, the list stays as it was.
    private func readFile() {
        do {
            let exists = FileManager.default.fileExists(atPath: file.path)
            let newWords = exists ? try [CustomWord].load(from: file) : []
            isFileUnreadable = false
            fileProblem = nil
            guard newWords != words else { return }
            words = newWords
            reload()
        } catch {
            isFileUnreadable = true
            fileProblem = "Could not read \(file.lastPathComponent), so its latest changes are not used. "
                + Self.explanation(of: error)
        }
    }

    /// Saving would otherwise overwrite what someone wrote by hand.
    private func keepUnreadableFile() throws {
        let copy = file.deletingPathExtension().appendingPathExtension("unreadable.json")
        if FileManager.default.fileExists(atPath: copy.path) { try FileManager.default.removeItem(at: copy) }
        try FileManager.default.copyItem(at: file, to: copy)
    }

    private static func explanation(of error: any Error) -> String {
        switch error as? DecodingError {
        case .dataCorrupted(let context):
            // Says where in the file the mistake is.
            (context.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String
                ?? context.debugDescription
        case .keyNotFound(let key, _): "An entry has no “\(key.stringValue)”."
        case .typeMismatch(_, let context), .valueNotFound(_, let context): context.debugDescription
        default: error.localizedDescription
        }
    }

    // MARK: The model

    /// Prepares the model for the current list, or lets go of it if the list is empty.
    func reload() {
        generation += 1
        let current = generation
        let usable = words.filter(\.isLongEnough)
        guard !usable.isEmpty else {
            unload()
            return
        }
        // Until the new list is ready, keep using the one before.
        if session == nil { modelState = .loading(nil) }
        let task = modelsTask ?? Task { try await self.loadModels() }
        modelsTask = task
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
        guard words.isEmpty else { return reload() }
        generation += 1
        let current = generation
        modelState = .loading(nil)
        Task {
            do {
                _ = try await CtcModels.download(progressHandler: progressHandler)
                if current == generation { modelState = .off }
            } catch {
                if current == generation { modelState = .failed(error.localizedDescription) }
            }
        }
    }

    /// Lets go of the model's files, so that they can be replaced or deleted.
    func unload() {
        generation += 1
        modelsTask?.cancel()
        modelsTask = nil
        session = nil
        modelState = .off
    }

    private func loadModels() async throws -> CtcModels {
        if let folder = SpeechModel.customWords.installedFolder { return try await CtcModels.loadDirect(from: folder) }
        return try await CtcModels.downloadAndLoad(progressHandler: progressHandler)
    }

    private var progressHandler: ProgressHandler {
        { [weak self] update in
            guard case .downloading = update.phase else { return }
            Task { @MainActor in
                guard let self, case .loading = self.modelState else { return }
                self.modelState = .loading(update.fractionCompleted)
            }
        }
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
        await Self.correct(transcript, words: words, session: session)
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
