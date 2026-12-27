import FluidAudio
import Foundation

/// The commands that run in place of the app, for checking the models without a microphone or any permissions.
enum CommandLineTool {
    /// Runs the command in the app's arguments and exits. Does nothing if there is none.
    static func runIfAsked() {
        if let files = files(after: "--transcribe", count: 1, usage: "<audio file>") {
            run { try await transcribeFile(files[0]) }
        }
        // See scripts/test-words.sh.
        if let files = files(after: "--test-words", count: 3, usage: "<word list> <sentences> <recordings folder>") {
            run { try await testCustomWords(list: files[0], sentences: files[1], recordings: files[2]) }
        }
    }

    private static func run(_ command: @escaping @Sendable () async throws -> Void) -> Never {
        Task {
            do {
                try await command()
                exit(0)
            } catch {
                printError("error: \(error.localizedDescription)")
                exit(1)
            }
        }
        dispatchMain()
    }

    /// The files after a flag, or nil if the flag was not given.
    private static func files(after flag: String, count: Int, usage: String) -> [URL]? {
        guard let index = CommandLine.arguments.firstIndex(of: flag) else { return nil }
        let files = CommandLine.arguments[(index + 1)...].prefix(count).map { URL(fileURLWithPath: $0) }
        guard files.count == count else {
            printError("usage: Dictate \(flag) \(usage)")
            exit(64)
        }
        return files
    }

    static func printError(_ text: String) {
        FileHandle.standardError.write(Data("\(text)\n".utf8))
    }
}

extension AudioSegment {
    /// Reads an audio file, at the sample rate that the speech model needs.
    init(file: URL) throws {
        self.init(
            samples: try AudioConverter(sampleRate: Transcriber.sampleRate).resampleAudioFile(file),
            sampleRate: Transcriber.sampleRate)
    }
}
