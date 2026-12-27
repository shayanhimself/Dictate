import Foundation

extension SpeechModel {
    /// The one release that this version of Dictate uses. Its files never change: a changed model goes in a new
    /// release, with a new address and fingerprint here.
    private static let release = URL(string: "https://github.com/shayanhimself/Dictate/releases/download/models-1/")!

    var archive: ModelArchive {
        switch self {
        case .transcription:
            ModelArchive(
                url: Self.release.appendingPathComponent("parakeet-ultra.zip"),
                sha256: "985f3a746f9f27bd09ef59c957279f277bfdfa82889e52e6799e3086dc6e9f4d",
                size: 553_851_105, unpackedSize: 632_317_378)
        case .customWords:
            ModelArchive(
                url: Self.release.appendingPathComponent("parakeet-ctc-110m-coreml.zip"),
                sha256: "3b443d86d0d78c7984e34ba0ee794b8fb69c1b01ad283cbe36b48f4d2889ce41",
                size: 89_256_263, unpackedSize: 102_811_931)
        }
    }

    /// The model on this Mac. Downloads it first if there is none.
    /// - Parameter progress: gets the part that is downloaded, from 0 to 1, then `nil` while the model is checked.
    func installedOrDownloadedFolder(progress: @escaping @Sendable (Double?) -> Void) async throws -> URL {
        if let installedFolder { return installedFolder }
        try await download(archive, to: downloadFolder, progress: progress)
        return downloadFolder
    }

    /// Puts the model in place only after every check. If anything fails, what is there now stays as it is.
    func download(
        _ archive: ModelArchive, to destination: URL, configuration: URLSessionConfiguration = .ephemeral,
        progress: @escaping @Sendable (Double?) -> Void
    ) async throws {
        let files = FileManager.default
        let parent = destination.deletingLastPathComponent()
        try files.createDirectory(at: parent, withIntermediateDirectories: true)
        // A temporary folder on the same disk. macOS empties it if Dictate quits before it can.
        let workspace = try files.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: parent, create: true)
        defer { try? files.removeItem(at: workspace) }
        let unpacked = try await archive.fetch(into: workspace, configuration: configuration, progress: progress)
        guard let source = Self.find(in: unpacked).complete[self] else { throw ModelDownloadError.incomplete }
        try await install(from: source, to: destination)
    }
}
