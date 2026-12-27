import AppKit
import SwiftUI

struct ShortcutSettings: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Picker("Dictate key", selection: $settings.dictateKey) {
                    ForEach(DictateKey.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                if settings.dictateKey == .function {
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
                Note("Hold it, speak, and let go.")
            }
            Section {
                Toggle("Hands-free", isOn: $settings.allowsHandsFree)
            } footer: {
                Note("Double-tap \(settings.dictateKey.name) to start, and tap it once to finish.")
            }
        }
        .formStyle(.grouped)
    }
}
