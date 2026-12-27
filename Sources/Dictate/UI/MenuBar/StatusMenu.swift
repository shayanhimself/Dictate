import AppKit
import Combine

/// The menu-bar item and its menu.
@MainActor
final class StatusMenu: NSObject {
    private let dictation: DictationController
    private let models: ModelLibrary
    private let settings: AppSettings
    private let showSettings: () -> Void
    private var changes: AnyCancellable?

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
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

    init(
        dictation: DictationController, models: ModelLibrary, settings: AppSettings,
        showSettings: @escaping () -> Void
    ) {
        self.dictation = dictation
        self.models = models
        self.settings = settings
        self.showSettings = showSettings
        super.init()
        buildMenu()
        refresh()
        changes = Publishers.Merge3(
            dictation.objectWillChange, models.objectWillChange, settings.objectWillChange
        )
        // They report a change just before it happens, so look a moment later.
        .receive(on: DispatchQueue.main)
        .sink { [weak self] in self?.refresh() }
    }

    private func buildMenu() {
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusLine.isEnabled = false
        for item in [copyLastItem, liveTextItem, settingsItem, accessibilityItem, microphoneItem, retryItem] {
            item.target = self
        }
        menu.items = [
            statusLine, .separator(), copyLastItem, liveTextItem, accessibilityItem, microphoneItem, retryItem,
            .separator(), settingsItem,
            NSMenuItem(title: "Quit Dictate", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"),
        ]
        statusItem.menu = menu
    }

    private func refresh() {
        let (status, symbol) = status
        statusLine.title = status
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Dictate: \(status)")
        statusItem.button?.contentTintColor = dictation.isRecording ? PillColors.accent : nil
        copyLastItem.isEnabled = dictation.lastText != nil
        liveTextItem.state = settings.showsLiveText ? .on : .off
        accessibilityItem.isHidden = Permission.accessibility.isGranted
        microphoneItem.isHidden = Permission.microphone.isGranted
        if case .failed = models.transcriptionState { retryItem.isHidden = false } else { retryItem.isHidden = true }
    }

    private var status: (text: String, symbol: String) {
        if dictation.isRecording { return ("Listening…", "mic.fill") }
        if dictation.isTranscribing { return ("Transcribing…", "ellipsis.circle") }
        if case .failed(let message) = models.transcriptionState {
            return ("Speech model failed: \(message)", "exclamationmark.triangle")
        }
        if !Permission.microphone.isGranted || !Permission.accessibility.isGranted {
            return ("Permission needed", "mic.slash")
        }
        if case .loading(let fraction) = models.transcriptionState {
            let percent = fraction.map { " \(Int($0 * 100))%" } ?? ""
            return ("Preparing speech model…\(percent)", "arrow.down.circle")
        }
        let hint = "Hold\(settings.allowsHandsFree ? " or double-tap" : "") \(settings.dictateKey.name) and speak"
        return (dictation.notice ?? hint, "mic")
    }

    @objc private func copyLast() {
        if let text = dictation.lastText { TextInserter.copy(text) }
    }

    @objc private func toggleLiveText() { settings.showsLiveText.toggle() }
    @objc private func openSettings() { showSettings() }
    @objc private func retryLoading() { models.loadTranscription() }
    @objc private func openAccessibilitySettings() { Permission.accessibility.openSettings() }
    @objc private func openMicrophoneSettings() { Permission.microphone.openSettings() }
}

extension StatusMenu: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) { refresh() }
}
