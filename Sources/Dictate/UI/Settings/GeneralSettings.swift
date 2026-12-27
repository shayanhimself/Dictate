import AVFoundation
import AppKit
import ServiceManagement
import SwiftUI

struct GeneralSettings: View {
    @ObservedObject var settings: AppSettings
    @ViewState private var loginStatus = SMAppService.mainApp.status
    @ViewState private var loginProblem: String?
    @ViewState private var microphones: [AVCaptureDevice] = []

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

    private func refresh() {
        loginStatus = SMAppService.mainApp.status
        microphones = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified
        ).devices
    }
}
