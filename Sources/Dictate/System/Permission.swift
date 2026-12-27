import AVFoundation
import AppKit

/// What the user must allow in System Settings before dictation works.
enum Permission {
    /// To notice the dictate key in other apps and to paste.
    case accessibility
    case microphone

    var isGranted: Bool {
        switch self {
        case .accessibility: AXIsProcessTrusted()
        case .microphone: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        }
    }

    /// Shows the system's question if it has not been answered yet. The one for the microphone waits for the
    /// answer, but Accessibility is allowed later, in System Settings.
    func request() async {
        switch self {
        case .accessibility:
            // The literal value of kAXTrustedCheckOptionPrompt, which Swift 6 treats as unsafe shared state.
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        case .microphone:
            _ = await AVCaptureDevice.requestAccess(for: .audio)
        }
    }

    @MainActor
    func openSettings() {
        let pane =
            switch self {
            case .accessibility: "Privacy_Accessibility"
            case .microphone: "Privacy_Microphone"
            }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
