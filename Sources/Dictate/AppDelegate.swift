import AVFoundation
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Shorter holds are treated as accidental taps.
    private static let minimumHold: TimeInterval = 0.3
    private static let maximumHold: TimeInterval = 120

    private let transcriber = Transcriber()
    private let recorder = AudioRecorder()
    private let hotkey = HotkeyMonitor()

    private var statusItem: NSStatusItem!
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let copyLastItem = NSMenuItem(
        title: "Copy Last Dictation", action: #selector(copyLast), keyEquivalent: "")
    private let accessibilityItem = NSMenuItem(
        title: "Allow Accessibility…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
    private let microphoneItem = NSMenuItem(
        title: "Allow Microphone…", action: #selector(openMicrophoneSettings), keyEquivalent: "")
    private let retryItem = NSMenuItem(
        title: "Retry Loading Speech Model", action: #selector(loadModel), keyEquivalent: "")

    private enum ModelState { case loading(Double?), ready, failed(String) }
    private var modelState = ModelState.loading(nil) { didSet { refresh() } }
    private var notice: String? { didSet { refresh() } }
    private var recordingStart: Date? { didSet { refresh() } }
    private var lastText: String? { didSet { refresh() } }
    private var pendingCount = 0 { didSet { refresh() } }
    private var pendingWork: Task<Void, Never>?
    private var recordingTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        hotkey.onEvent = { [weak self] in self?.handle($0) }
        loadModel()
        Task {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            refresh()
            await waitForAccessibility()
        }
    }

    // MARK: Setup

    @objc private func loadModel() {
        modelState = .loading(nil)
        Task {
            do {
                try await transcriber.load { fraction in
                    Task { @MainActor in
                        guard case .loading = self.modelState else { return }
                        self.modelState = .loading(fraction)
                    }
                }
                modelState = .ready
            } catch {
                modelState = .failed(error.localizedDescription)
            }
        }
    }

    /// Key events arrive only when the monitor is installed after access is granted.
    private func waitForAccessibility() async {
        // The literal value of kAXTrustedCheckOptionPrompt, which Swift 6 treats as unsafe shared state.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) {
            while !AXIsProcessTrusted() { try? await Task.sleep(for: .seconds(1)) }
        }
        hotkey.start()
        refresh()
    }

    // MARK: Dictation

    private func handle(_ event: HotkeyMonitor.Event) {
        switch event {
        case .pressed: startRecording()
        case .released: finishRecording()
        case .cancelled: endRecording()
        }
    }

    private func startRecording() {
        guard case .ready = modelState, microphoneAllowed else {
            refresh()
            return
        }
        do {
            // Start on key-down, not after the minimum hold, so the first word is not cut off.
            try recorder.start()
            notice = nil
            recordingStart = Date()
            recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkRecording() }
            }
        } catch {
            notice = "Microphone error: \(error.localizedDescription)"
        }
    }

    private func checkRecording() {
        hotkey.checkForMissedRelease()
        if let recordingStart, Date().timeIntervalSince(recordingStart) >= Self.maximumHold {
            finishRecording()
        }
    }

    @discardableResult
    private func endRecording() -> AudioRecorder.Recording? {
        guard recordingStart != nil else { return nil }
        recordingTimer?.invalidate()
        recordingTimer = nil
        recordingStart = nil
        return recorder.stop()
    }

    private func finishRecording() {
        guard let start = recordingStart else { return }
        let held = Date().timeIntervalSince(start)
        guard let recording = endRecording(), held >= Self.minimumHold, !recording.samples.isEmpty else { return }

        // One at a time, in the order they were spoken.
        let previous = pendingWork
        pendingCount += 1
        pendingWork = Task {
            await previous?.value
            await transcribeAndInsert(recording)
            pendingCount -= 1
        }
    }

    private func transcribeAndInsert(_ recording: AudioRecorder.Recording) async {
        do {
            let text = try await transcriber.transcribe(recording.samples, sampleRate: recording.sampleRate)
            guard !text.isEmpty else {
                notice = "No speech heard"
                return
            }
            lastText = text
            if await TextInserter.insert(text) == .copiedOnly {
                notice = "Copied: can't type in this field"
            }
        } catch {
            notice = "Transcription failed: \(error.localizedDescription)"
        }
    }

    // MARK: Menu

    private var microphoneAllowed: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusLine.isEnabled = false
        for item in [copyLastItem, accessibilityItem, microphoneItem, retryItem] { item.target = self }
        menu.items = [
            statusLine, .separator(), copyLastItem, accessibilityItem, microphoneItem, retryItem, .separator(),
            NSMenuItem(title: "Quit Dictate", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"),
        ]
        statusItem.menu = menu
        refresh()
    }

    private func refresh() {
        guard statusItem != nil else { return }
        let trusted = AXIsProcessTrusted()
        var symbol = "mic"
        let status: String

        if recordingStart != nil {
            (status, symbol) = ("Listening…", "mic.fill")
        } else if pendingCount > 0 {
            (status, symbol) = ("Transcribing…", "ellipsis.circle")
        } else if case .failed(let message) = modelState {
            (status, symbol) = ("Speech model failed: \(message)", "exclamationmark.triangle")
        } else if !microphoneAllowed || !trusted {
            (status, symbol) = ("Permission needed", "mic.slash")
        } else if case .loading(let fraction) = modelState {
            let percent = fraction.map { " \(Int($0 * 100))%" } ?? ""
            (status, symbol) = ("Preparing speech model…\(percent)", "arrow.down.circle")
        } else {
            status = notice ?? "Hold Right ⌘ and speak"
        }

        statusLine.title = status
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Dictate: \(status)")
        statusItem.button?.contentTintColor = recordingStart != nil ? .systemRed : nil
        copyLastItem.isEnabled = lastText != nil
        accessibilityItem.isHidden = trusted
        microphoneItem.isHidden = microphoneAllowed
        if case .failed = modelState { retryItem.isHidden = false } else { retryItem.isHidden = true }
    }

    @objc private func copyLast() {
        if let lastText { TextInserter.copy(lastText) }
    }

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
