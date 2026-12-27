import Combine
import Foundation

/// The user's word list, kept in a file that other apps may edit too.
@MainActor
final class CustomWordList: ObservableObject {
    static let defaultFile = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Dictate/words.json")

    @Published private(set) var words: [CustomWord] = []
    /// Why the list could not be read or saved.
    @Published private(set) var fileProblem: String?

    private let file: URL
    private var watcher: FolderWatcher?
    private var isFileUnreadable = false

    init(file: URL = defaultFile) { self.file = file }

    /// Reads the list, and follows later changes to the file.
    func start() {
        readFile()
        let folder = file.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        watcher = FolderWatcher(folder) { [weak self] in self?.readFile() }
    }

    /// Changes the list and saves it.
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
    }

    /// Uses what is in the file. If it cannot be read, the list stays as it was.
    private func readFile() {
        do {
            let exists = FileManager.default.fileExists(atPath: file.path)
            let newWords = exists ? try [CustomWord].load(from: file) : []
            isFileUnreadable = false
            fileProblem = nil
            if newWords != words { words = newWords }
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
}
