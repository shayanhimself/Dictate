import AppKit
import SwiftUI

struct ShortcutSettings: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var recorder: ShortcutRecorder

    var body: some View {
        Form {
            Section {
                Picker("Shortcut", selection: $settings.shortcut) {
                    ForEach(DictateKey.allCases, id: \.self) { Text($0.name).tag(Shortcut.key($0)) }
                    if case .combination(let combination) = settings.shortcut {
                        Text(combination.name).tag(settings.shortcut)
                    }
                }
                .disabled(recorder.isRecording)
                LabeledContent("Key combination") {
                    if recorder.isRecording {
                        Text("Press the keys…").foregroundStyle(.secondary)
                        Button("Cancel", action: recorder.stop)
                    } else {
                        Button("Choose…", action: recorder.start)
                    }
                }
                if let problem = recorder.problem { Problem(problem) }
                if settings.shortcut == .key(.function) {
                    LabeledContent {
                        Button("Open Keyboard Settings…") {
                            NSWorkspace.shared.open(
                                URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
                        }
                    } label: {
                        Text("Set “Press 🌐 key to” to “Do Nothing”, or macOS also reacts to this key.")
                    }
                }
            } footer: {
                Note(footer)
            }
            Section {
                Toggle("Hands-free", isOn: $settings.allowsHandsFree)
            } footer: {
                Note("Double-tap \(settings.shortcut.name) to start, and tap it once to finish.")
            }
        }
        .formStyle(.grouped)
        .onDisappear(perform: recorder.stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in recorder.stop() }
    }

    private var footer: String {
        guard case .combination(let combination) = settings.shortcut else { return "Hold it, speak, and let go." }
        return "Hold it, speak, and let go. While Dictate runs, \(combination.name) does nothing in other apps."
    }
}
