import AppKit

// `Dictate --transcribe file.wav` runs the speech model once and prints the text.
// It lets you check the model without a microphone or any permissions.
if let flag = CommandLine.arguments.firstIndex(of: "--transcribe") {
    guard CommandLine.arguments.count > flag + 1 else {
        FileHandle.standardError.write(Data("usage: Dictate --transcribe <audio file>\n".utf8))
        exit(64)
    }
    let url = URL(fileURLWithPath: CommandLine.arguments[flag + 1])
    // No top-level `await`: it would make this file async, and tasks on the main
    // actor would then never run while `app.run()` below is running.
    Task {
        do {
            try await transcribeFile(url)
            exit(0)
        } catch {
            FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
    dispatchMain()
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
