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
                if settings.shortcut == .key(.leftCommand) || settings.shortcut == .key(.rightCommand) {
                    LabeledContent {
                        Button("Open Siri Settings…") {
                            NSWorkspace.shared.open(
                                URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension")!)
                        }
                    } label: {
                        Text("If a double tap also opens Siri, change “Keyboard shortcut” in its settings.")
                    }
                }
            } footer: {
                Note(footer)
            }
            // Such a key is always hands-free if the second tap is not held.
            if !settings.shortcut.needsDoubleTap {
                Section {
                    Toggle("Hands-free", isOn: $settings.allowsHandsFree)
                } footer: {
                    Note("Double-tap \(settings.shortcut.name) to start, and tap it once to finish.")
                }
            }
        }
        .formStyle(.grouped)
        .onDisappear(perform: recorder.stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in recorder.stop() }
    }

    private var footer: String {
        if settings.shortcut.needsDoubleTap {
            return """
                Double-tap it and hold the second tap, speak, and let go. Or double-tap without holding to talk \
                hands-free, and tap it once to finish. Shortcuts with \(settings.shortcut.name) work as usual.
                """
        }
        guard case .combination(let combination) = settings.shortcut else { return "Hold it, speak, and let go." }
        return "Hold it, speak, and let go. While Dictate runs, \(combination.name) does nothing in other apps."
    }
}
