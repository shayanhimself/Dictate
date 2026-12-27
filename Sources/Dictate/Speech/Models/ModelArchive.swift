import CryptoKit
import Foundation
import os

/// A model as one zip file on the internet, with the fingerprint it must have.
struct ModelArchive: Sendable {
    let url: URL
    let sha256: String
    /// In bytes.
    let size: Int64
    /// In bytes, of the files in the zip.
    let unpackedSize: Int64

    /// Downloads the zip, checks it and unpacks it. Leaves nothing outside `workspace`.
    /// - Parameters:
    ///   - workspace: an empty folder, which the caller removes.
    ///   - progress: gets the part that is downloaded, from 0 to 1, then `nil` while the file is checked.
    /// - Returns: the folder with what was in the zip.
    @concurrent
    func fetch(
        into workspace: URL, configuration: URLSessionConfiguration = .ephemeral,
        progress: @escaping @Sendable (Double?) -> Void
    ) async throws -> URL {
        do {
            try checkFreeSpace(at: workspace)
            let zip = workspace.appendingPathComponent("model.zip")
            try await download(to: zip, configuration: configuration, progress: progress)
            progress(nil)
            guard try Self.sha256(of: zip) == sha256 else { throw ModelDownloadError.wrongFingerprint }
            let folder = workspace.appendingPathComponent("unpacked")
            try await Self.unpack(zip, to: folder)
            try Task.checkCancellation()
            return folder
        } catch {
            // A cancelled download reports its own error.
            try Task.checkCancellation()
            throw ModelDownloadError.readable(error)
        }
    }

    private func checkFreeSpace(at folder: URL) throws {
        let needed = size + unpackedSize
        let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        // Some kinds of disk always report 0.
        guard let free = values?.volumeAvailableCapacityForImportantUsage, free > 0 else { return }
        if free < needed { throw ModelDownloadError.notEnoughSpace(needed: needed) }
    }

    private func download(
        to file: URL, configuration: URLSessionConfiguration, progress: @escaping @Sendable (Double?) -> Void
    ) async throws {
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (download, response) = try await session.download(from: url, delegate: ProgressReporter(progress))
        defer { try? FileManager.default.removeItem(at: download) }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: break
        case 404: throw ModelDownloadError.notFound
        case let status: throw ModelDownloadError.serverError(status ?? 0)
        }
        // A network with a sign-in page answers with that page instead of the file.
        let handle = try FileHandle(forReadingFrom: download)
        defer { try? handle.close() }
        if try response.mimeType == "text/html" || handle.read(upToCount: 1) == Data("<".utf8) {
            throw ModelDownloadError.webPage
        }
        try FileManager.default.moveItem(at: download, to: file)
    }

    private static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        var isAtEnd = false
        while !isAtEnd {
            try Task.checkCancellation()
            try autoreleasepool {
                let data = try handle.read(upToCount: 4 << 20) ?? Data()
                hash.update(data: data)
                isAtEnd = data.isEmpty
            }
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Foundation cannot read zip files, so this uses the tool that comes with macOS.
    private static func unpack(_ zip: URL, to folder: URL) async throws {
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", zip.path, folder.path]
        ditto.standardError = FileHandle.nullDevice
        let status = try await withCheckedThrowingContinuation { continuation in
            ditto.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do { try ditto.run() } catch { continuation.resume(throwing: error) }
        }
        guard status == 0 else { throw ModelDownloadError.cannotUnpack }
    }
}

/// Reports each whole percent of a download once.
private final class ProgressReporter: NSObject, URLSessionTaskDelegate, Sendable {
    private let progress: @Sendable (Double?) -> Void
    private let observation = OSAllocatedUnfairLock<NSKeyValueObservation?>(uncheckedState: nil)
    private let lastPercent = OSAllocatedUnfairLock(initialState: -1)

    init(_ progress: @escaping @Sendable (Double?) -> Void) { self.progress = progress }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        let new = task.progress.observe(\.fractionCompleted) { [progress, lastPercent] current, _ in
            let percent = Int(current.fractionCompleted * 100)
            let isNew = lastPercent.withLock { last in
                defer { last = max(last, percent) }
                return percent > last
            }
            if isNew { progress(Double(percent) / 100) }
        }
        observation.withLockUnchecked { $0 = new }
    }
}
