import AppKit

/// The menu-bar item, and the wiring between dictation, menu and pill.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = DictationController()
    private let pill = PillPanel()
    private lazy var settingsWindow = SettingsWindow(controller: controller)

    private var statusItem: NSStatusItem!
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let copyLastItem = NSMenuItem(
        title: "Copy Last Dictation", action: #selector(copyLast), keyEquivalent: "")
    private let liveTextItem = NSMenuItem(
        title: "Show Live Text", action: #selector(toggleLiveText), keyEquivalent: "")
    private let settingsItem = NSMenuItem(
        title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
    private let accessibilityItem = NSMenuItem(
        title: "Allow Accessibility…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
    private let microphoneItem = NSMenuItem(
        title: "Allow Microphone…", action: #selector(openMicrophoneSettings), keyEquivalent: "")
    private let retryItem = NSMenuItem(
        title: "Retry Loading Speech Model", action: #selector(retryLoading), keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = .forShortcuts()
        buildMenu()
        controller.onChange = { [weak self] in self?.refresh() }
        controller.onPillUpdate = { [weak self] in self?.pill.update($0, level: $1) }
        controller.start()
    }

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusLine.isEnabled = false
        for item in [copyLastItem, liveTextItem, settingsItem, accessibilityItem, microphoneItem, retryItem] { item.target = self }
        menu.items = [
            statusLine, .separator(), copyLastItem, liveTextItem, accessibilityItem, microphoneItem, retryItem,
            .separator(), settingsItem,
            NSMenuItem(title: "Quit Dictate", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"),
        ]
        statusItem.menu = menu
        refresh()
    }

    private func refresh() {
        let trusted = AXIsProcessTrusted()
        let microphoneAllowed = controller.microphoneAllowed
        var symbol = "mic"
        let status: String

        if controller.isRecording {
            (status, symbol) = ("Listening…", "mic.fill")
        } else if controller.isTranscribing {
            (status, symbol) = ("Transcribing…", "ellipsis.circle")
        } else if case .failed(let message) = controller.modelState {
            (status, symbol) = ("Speech model failed: \(message)", "exclamationmark.triangle")
        } else if !microphoneAllowed || !trusted {
            (status, symbol) = ("Permission needed", "mic.slash")
        } else if case .loading(let fraction) = controller.modelState {
            let percent = fraction.map { " \(Int($0 * 100))%" } ?? ""
            (status, symbol) = ("Preparing speech model…\(percent)", "arrow.down.circle")
        } else {
            status = controller.notice
                ?? "Hold\(controller.allowsHandsFree ? " or double-tap" : "") \(controller.dictateKey.name) and speak"
        }

        statusLine.title = status
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Dictate: \(status)")
        statusItem.button?.contentTintColor = controller.isRecording ? .systemOrange : nil
        copyLastItem.isEnabled = controller.lastText != nil
        liveTextItem.state = controller.showsLiveText ? .on : .off
        accessibilityItem.isHidden = trusted
        microphoneItem.isHidden = microphoneAllowed
        if case .failed = controller.modelState { retryItem.isHidden = false } else { retryItem.isHidden = true }
    }

    @objc private func copyLast() {
        if let text = controller.lastText { TextInserter.copy(text) }
    }

    @objc private func toggleLiveText() {
        controller.showsLiveText.toggle()
        refresh()
    }

    @objc private func openSettings() { settingsWindow.show() }
    @objc private func retryLoading() { controller.loadModel() }
    @objc private func openAccessibilitySettings() { openPrivacySettings("Privacy_Accessibility") }
    @objc private func openMicrophoneSettings() { openPrivacySettings("Privacy_Microphone") }

    private func openPrivacySettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) { refresh() }
}
