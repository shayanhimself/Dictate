import CryptoKit
import Foundation
import Testing
import os

@testable import Dictate

/// Answers every request in place of the internet.
private final class StubServer: URLProtocol {
    enum Answer {
        case response(status: Int, type: String, body: Data)
        case failure(URLError.Code)
        case nothing
    }

    static let answer = OSAllocatedUnfairLock(initialState: Answer.nothing)

    static var configuration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        return configuration
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        switch Self.answer.withLock({ $0 }) {
        case .response(let status, let type, let body):
            let headers = ["Content-Type": type, "Content-Length": "\(body.count)"]
            let response = HTTPURLResponse(
                url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case .nothing: break
        }
    }
}

/// One at a time, because they share the stub server.
@Suite(.serialized) struct ModelDownloadTests {
    private let zipType = "application/octet-stream"

    private func withFolder(_ body: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(folder)
    }

    /// A zip with the folder `model` and one file in it.
    private func makeZip(in folder: URL) throws -> Data {
        let model = folder.appendingPathComponent("model")
        try FileManager.default.createDirectory(at: model, withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: model.appendingPathComponent("file.txt"))
        let zip = folder.appendingPathComponent("source.zip")
        let ditto = try Process.run(
            URL(fileURLWithPath: "/usr/bin/ditto"), arguments: ["-c", "-k", "--keepParent", model.path, zip.path])
        ditto.waitUntilExit()
        return try Data(contentsOf: zip)
    }

    private func archive(of data: Data, size: Int64 = 1) -> ModelArchive {
        ModelArchive(
            url: URL(string: "https://example.com/model.zip")!,
            sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(),
            size: size, unpackedSize: 1)
    }

    /// Downloads a model over an installed one, and expects the installed one to stay as it was.
    private func expectFailure(
        _ expected: ModelDownloadError, answer: StubServer.Answer, archive: ModelArchive? = nil
    ) async throws {
        try await withFolder { folder in
            let installed = folder.appendingPathComponent("models/installed")
            try FileManager.default.createDirectory(at: installed, withIntermediateDirectories: true)
            try Data("old".utf8).write(to: installed.appendingPathComponent("file"))
            StubServer.answer.withLock { $0 = answer }
            await #expect(throws: expected) {
                try await SpeechModel.customWords.download(
                    archive ?? self.archive(of: Data()), to: installed, configuration: StubServer.configuration
                ) { _ in }
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath: installed.path) == ["file"])
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path + "/models") == ["installed"])
        }
    }

    @Test func unpacksAFileWithTheRightFingerprint() async throws {
        try await withFolder { folder in
            let zip = try makeZip(in: folder)
            let workspace = folder.appendingPathComponent("workspace")
            try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
            StubServer.answer.withLock { $0 = .response(status: 200, type: zipType, body: zip) }
            let reported = OSAllocatedUnfairLock(initialState: [Double?]())
            let unpacked = try await archive(of: zip).fetch(
                into: workspace, configuration: StubServer.configuration
            ) { fraction in reported.withLock { $0.append(fraction) } }
            let text = try String(contentsOf: unpacked.appendingPathComponent("model/file.txt"), encoding: .utf8)
            #expect(text == "hello")
            #expect(reported.withLock { $0.last } == .some(nil))
        }
    }

    @Test func rejectsAWrongFingerprint() async throws {
        try await expectFailure(
            .wrongFingerprint, answer: .response(status: 200, type: zipType, body: Data("PK damaged".utf8)))
    }

    @Test func rejectsAWebPage() async throws {
        let page = Data("<!DOCTYPE html><html></html>".utf8)
        // Even if the fingerprint is that of the page, and whatever the server calls it.
        for type in ["text/html", zipType] {
            try await expectFailure(
                .webPage, answer: .response(status: 200, type: type, body: page), archive: archive(of: page))
        }
    }

    @Test func rejectsErrorAnswers() async throws {
        try await expectFailure(.notFound, answer: .response(status: 404, type: "text/html", body: Data("no".utf8)))
        try await expectFailure(
            .serverError(503), answer: .response(status: 503, type: "text/html", body: Data("no".utf8)))
    }

    @Test func reportsNoConnection() async throws {
        for code in [URLError.Code.notConnectedToInternet, .timedOut, .serverCertificateUntrusted, .unknown] {
            try await expectFailure(.noConnection, answer: .failure(code))
        }
    }

    @Test func checksFreeSpaceFirst() async throws {
        let size = Int64.max / 2
        try await expectFailure(
            .notEnoughSpace(needed: size + 1), answer: .nothing, archive: archive(of: Data(), size: size))
    }

    @Test func rejectsAZipWithoutTheModel() async throws {
        try await withFolder { folder in
            let zip = try makeZip(in: folder)
            try await expectFailure(
                .incomplete, answer: .response(status: 200, type: zipType, body: zip), archive: archive(of: zip))
        }
    }

    @Test(.timeLimit(.minutes(1))) func canBeCancelled() async throws {
        try await withFolder { folder in
            StubServer.answer.withLock { $0 = .nothing }
            let archive = archive(of: Data())
            let task = Task {
                try await SpeechModel.customWords.download(
                    archive, to: folder.appendingPathComponent("model"), configuration: StubServer.configuration
                ) { _ in }
            }
            try await Task.sleep(for: .milliseconds(100))
            task.cancel()
            await #expect(throws: CancellationError.self) { try await task.value }
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
        }
    }

    @Test func recognizesConnectionErrorsOfEveryKind() {
        let proxy = NSError(domain: kCFErrorDomainCFNetwork as String, code: 310)
        let refused = NSError(domain: NSPOSIXErrorDomain, code: Int(ECONNREFUSED))
        #expect(ModelDownloadError.readable(proxy) == .noConnection)
        #expect(ModelDownloadError.readable(refused) == .noConnection)
        #expect(ModelDownloadError.readable(URLError(.cannotWriteToFile)) == .other)
    }

    @Test func recognizesAFullDisk() {
        let posix = NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
        let wrapped = NSError(
            domain: NSURLErrorDomain, code: URLError.cannotWriteToFile.rawValue,
            userInfo: [NSUnderlyingErrorKey: posix])
        #expect(ModelDownloadError.readable(wrapped) == .notEnoughSpace(needed: nil))
        #expect(ModelDownloadError.readable(CocoaError(.fileWriteOutOfSpace)) == .notEnoughSpace(needed: nil))
    }

    @Test func everyModelComesFromOneFixedRelease() {
        for model in SpeechModel.allCases {
            let address = model.archive.url.absoluteString
            #expect(address.hasPrefix("https://github.com/shayanhimself/Dictate/releases/download/models-1/"))
            #expect(model.archive.sha256.count == 64)
        }
    }
}
