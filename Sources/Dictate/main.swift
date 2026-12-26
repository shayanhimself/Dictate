import AppKit

/// Runs one command in place of the app.
///
/// No top-level `await`: it would make this file async, and tasks on the main
/// actor would then never run while `app.run()` below is running.
func runCommand(_ command: @escaping @Sendable () async throws -> Void) -> Never {
    Task {
        do {
            try await command()
            exit(0)
        } catch {
            FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
    dispatchMain()
}

/// The files after a flag, or nil if the flag was not given.
func files(after flag: String, count: Int, usage: String) -> [URL]? {
    guard let index = CommandLine.arguments.firstIndex(of: flag) else { return nil }
    let files = CommandLine.arguments[(index + 1)...].prefix(count).map { URL(fileURLWithPath: $0) }
    guard files.count == count else {
        FileHandle.standardError.write(Data("usage: Dictate \(flag) \(usage)\n".utf8))
        exit(64)
    }
    return files
}

// Runs the speech model once and prints the text. It lets you check the model without a
// microphone or any permissions.
if let files = files(after: "--transcribe", count: 1, usage: "<audio file>") {
    runCommand { try await transcribeFile(files[0]) }
}

// Measures custom words on recorded sentences. See scripts/test-words.sh.
if let files = files(after: "--test-words", count: 3, usage: "<word list> <sentences> <recordings folder>") {
    runCommand { try await testCustomWords(list: files[0], sentences: files[1], recordings: files[2]) }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
