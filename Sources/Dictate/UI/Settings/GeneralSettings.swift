import AVFoundation
import AppKit
import ServiceManagement
import SwiftUI

struct GeneralSettings: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var dictation: DictationController
    @ViewState private var loginStatus = SMAppService.mainApp.status
    @ViewState private var loginProblem: String?
    @ViewState private var microphones: [AVCaptureDevice] = []
    @ViewState private var isAccessLimited = false

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: launchAtLogin)
                if loginStatus == .requiresApproval {
                    LabeledContent("Allow Dictate in System Settings to finish.") {
                        Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
                if let loginProblem { Problem(loginProblem) }
            }
            Section {
                Picker("Microphone", selection: $settings.microphoneID) {
                    Text("System default").tag(String?.none)
                    ForEach(microphones, id: \.uniqueID) { Text($0.localizedName).tag(String?.some($0.uniqueID)) }
                    if let missing = missingMicrophone {
                        Text("Chosen microphone (not connected)").tag(String?.some(missing))
                    }
                }
            } footer: {
                if missingMicrophone != nil { Note("Dictate uses the system default until it is connected again.") }
            }
            Section {
                LabeledContent("Paste automatically") {
                    if dictation.pastesText {
                        Text("On")
                    } else {
                        Button("Turn On…", action: allowPasting)
                    }
                }
                if isAccessLimited, !dictation.pastesText {
                    Problem("Dictate may control only some apps, which is not enough. Choose “Bypass System Protections”.")
                }
            } footer: {
                Note(pasteNote)
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: refresh)
        // The user may have come back from System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasConnectedNotification)) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasDisconnectedNotification)) { _ in refresh() }
    }

    private var missingMicrophone: String? {
        settings.microphoneID.flatMap { id in microphones.contains { $0.uniqueID == id } ? nil : id }
    }

    private var launchAtLogin: Binding<Bool> {
        Binding {
            loginStatus == .enabled || loginStatus == .requiresApproval
        } set: { isOn in
            loginProblem = nil
            do {
                if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                loginProblem = error.localizedDescription
            }
            loginStatus = SMAppService.mainApp.status
        }
    }

    private var pasteNote: String {
        let page = "System Settings > Privacy & Security > \(Permission.accessibilityPageName)"
        if dictation.pastesText {
            return "Dictate pastes the text and restores the clipboard. To turn this off, remove Dictate in \(page)."
        }
        var note = """
            Now Dictate copies the text, and you press ⌘V. To paste for you, it needs a broad permission, which \
            lets an app see the screen, read every key press and control other apps. Dictate uses it only for its \
            shortcut and for pasting.
            """
        if #available(macOS 27.3, *) {
            note += " In \(page), click +, choose Dictate, then choose “Bypass System Protections”."
        } else {
            note += " Allow Dictate in \(page)."
        }
        return note
    }

    private func allowPasting() {
        Task {
            // Adds Dictate to the list on versions of macOS that still do that.
            await Permission.accessibility.request()
            Permission.accessibility.openSettings()
        }
    }

    private func refresh() {
        isAccessLimited = Permission.isAccessibilityLimited
        loginStatus = SMAppService.mainApp.status
        microphones = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified
        ).devices
    }
}
