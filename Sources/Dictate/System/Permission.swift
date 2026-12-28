import AVFoundation
import AppKit

/// What the user can allow in System Settings.
enum Permission {
    /// Optional: to paste, and to notice key events in other apps.
    case accessibility
    /// Nothing works without it.
    case microphone

    var isGranted: Bool {
        switch self {
        case .accessibility: AXIsProcessTrusted() && Self.isTrustedForAllApps
        case .microphone: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        }
    }

    /// Accessibility is allowed, but only for some apps. Key events then do not arrive, so it is of no use.
    static var isAccessibilityLimited: Bool { AXIsProcessTrusted() && !isTrustedForAllApps }

    /// Only macOS 27.3 and later can limit the permission to some apps.
    private static var isTrustedForAllApps: Bool {
        guard #available(macOS 27.3, *) else { return true }
        // Without the option, the answer would be about any app at all.
        guard let allApps = allAppsOption else { return false }
        return AXIsProcessTrustedWithOptions(trustOptions(prompt: false, allApps))
    }

    /// Makes the check about all apps. Nil before macOS 27.3.
    ///
    /// Looked up while running, because only the macOS 27.3 SDK has these constants.
    private static let allAppsOption: [String: String]? = {
        func constant(_ name: String) -> String? {
            let anyLibrary = UnsafeMutableRawPointer(bitPattern: -2)  // RTLD_DEFAULT
            return dlsym(anyLibrary, name)?.load(as: CFString?.self) as String?
        }
        guard let key = constant("kAXTrustedCheckOptionTargetBundleIdentifier"),
            let allApps = constant("kAXTrustedCheckTargetAllApplications")
        else { return nil }
        return [key: allApps]
    }()

    /// Always says whether to prompt, because macOS 26 crashes on options without it.
    private static func trustOptions(prompt: Bool, _ others: [String: String]) -> CFDictionary {
        // The literal value of kAXTrustedCheckOptionPrompt, which Swift 6 treats as unsafe shared state.
        var options: [String: Any] = others
        options["AXTrustedCheckOptionPrompt"] = prompt
        return options as CFDictionary
    }

    /// The page for Accessibility under Privacy & Security in System Settings.
    static var accessibilityPageName: String {
        if #available(macOS 27.3, *) { return "System & App Protection Override" }
        if #available(macOS 27.0, *) { return "Device Control and Data Access" }
        return "Accessibility"
    }

    /// Shows the system's question if it has not been answered yet. The one for the microphone waits for the
    /// answer, but Accessibility is allowed later, in System Settings.
    func request() async {
        switch self {
        case .accessibility:
            _ = AXIsProcessTrustedWithOptions(Self.trustOptions(prompt: true, Self.allAppsOption ?? [:]))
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
