import AVFoundation
import AppKit

/// Runs dictation from key press to paste, and holds the state shown by the menu and the pill.
@MainActor
final class DictationController {
    private static let maximumRecording: TimeInterval = 600
    /// Show the elapsed time after this long.
    private static let elapsedDelay: TimeInterval = 30
    /// Count down for this long before the limit.
    private static let countdownLength: TimeInterval = 30
    private static let messageDuration: Duration = .seconds(2)
    private static let tickInterval: TimeInterval = 1.0 / 20

    enum ModelState { case loading(Double?), ready, failed(String) }

    /// What a press of Right Command started.
    private struct Session {
        /// Why nothing is being recorded, if dictation is not possible yet.
        let blockedReason: String?
        let start = Date()
        var isHandsFree = false

        var duration: TimeInterval { Date().timeIntervalSince(start) }
    }

    /// Called when something the menu shows has changed.
    var onChange: (() -> Void)?
    /// Called when the pill may have changed, and regularly while it moves.
    var onPillUpdate: ((PillState, Float) -> Void)?

    private(set) var modelState = ModelState.loading(nil) { didSet { onChange?() } }
    /// The outcome of the last dictation, if it needs explaining.
    private(set) var notice: String? { didSet { onChange?() } }
    private(set) var lastText: String? { didSet { onChange?() } }
    var isRecording: Bool { session != nil && session?.blockedReason == nil }
    var isTranscribing: Bool { !pending.isEmpty }
    var microphoneAllowed: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }

    private let transcriber = Transcriber()
    private let recorder = AudioRecorder()
    private let hotkey = HotkeyMonitor()

    /// Shows the words in the pill while you speak.
    var showsLiveText = UserDefaults.standard.object(forKey: "showLiveText") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(showsLiveText, forKey: "showLiveText")
            if !showsLiveText { stopPreview() }
        }
    }
    private var preview: LivePreview?

    private var session: Session? { didSet { stateChanged() } }
    private var timer: Timer?
    /// Stops macOS from slowing the app down during a long dictation.
    private var activity: (any NSObjectProtocol)?

    /// Recordings being transcribed or waiting for their turn.
    private var pending: [UUID: Task<Void, Never>] = [:] { didSet { stateChanged() } }
    private var lastWork: Task<Void, Never>?

    /// Shown in the pill for a moment.
    private var message: PillState? { didSet { stateChanged() } }
    private var messageTimeout: Task<Void, Never>?

    func start() {
        hotkey.onEvent = { [weak self] in self?.handle($0) }
        recorder.onInterrupted = { [weak self] in
            self?.hotkey.reset()
            self?.finish()
        }
        loadModel()
        Task {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            onChange?()
            await waitForAccessibility()
        }
    }

    // MARK: Setup

    func loadModel() {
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
            while !AXIsProcessTrusted() {
                // Lets the pill explain why holding the key does nothing.
                hotkey.pollWithoutAccess()
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        hotkey.start()
        onChange?()
    }

    private var blockedReason: String? {
        if case .failed = modelState { return "Speech model failed to load. See the Dictate menu." }
        if !AXIsProcessTrusted() { return "Allow Accessibility in the Dictate menu" }
        if !microphoneAllowed { return "Allow Microphone in the Dictate menu" }
        if case .loading(let fraction) = modelState {
            return "Preparing speech model…" + (fraction.map { " \(Int($0 * 100))%" } ?? "")
        }
        return nil
    }

    // MARK: Dictation

    private func handle(_ event: HotkeyStateMachine.Output) {
        switch event {
        case .pressed:
            begin()
        case .handsFreeStarted:
            if session?.blockedReason != nil {
                hotkey.reset()
                finish()
            } else if session != nil {
                session?.isHandsFree = true
            } else {
                // The microphone failed to start on the second press.
                hotkey.reset()
            }
        case .finished:
            finish()
        case .cancelled:
            endSession()
        case .escaped:
            endSession()
            cancelTranscriptions()
            show(nil)
        }
    }

    private func begin() {
        if let blockedReason {
            session = Session(blockedReason: blockedReason)
        } else {
            do {
                // Start on key-down, not after the minimum hold, so the first word is not cut off.
                try recorder.start()
            } catch {
                report("Microphone error: \(error.localizedDescription)")
                return
            }
            notice = nil
            if showsLiveText { preview = LivePreview(recorder: recorder, transcriber: transcriber) }
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Dictating")
            // Created after the microphone starts, which can take a while, so that a
            // release waiting in the queue is handled before the pill appears.
            session = Session(blockedReason: nil)
        }
        let timer = Timer(timeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // Common modes keep it running while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        hotkey.poll()
        guard let session else { return }
        if session.blockedReason == nil, session.duration >= Self.maximumRecording {
            hotkey.reset()
            finish()
        } else {
            updatePill()
        }
    }

    /// Ends the session and returns what it recorded.
    @discardableResult
    private func endSession() -> [AudioSegment] {
        guard session != nil else { return [] }
        timer?.invalidate()
        timer = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        stopPreview()
        let recording = recorder.stop()
        session = nil
        return recording
    }

    private func stopPreview() {
        preview?.stop()
        preview = nil
    }

    private func finish() {
        guard let session else { return }
        let recording = endSession()
        if let reason = session.blockedReason {
            show(.message(reason))
        } else if recording.isEmpty {
            report("No sound from the microphone")
        } else {
            transcribe(recording)
        }
    }

    private func transcribe(_ recording: [AudioSegment]) {
        show(nil)
        // One at a time, in the order they were spoken.
        let previous = lastWork
        let id = UUID()
        let work = Task {
            await previous?.value
            await transcribeAndInsert(recording, id: id)
            pending[id] = nil
        }
        pending[id] = work
        lastWork = work
    }

    private func transcribeAndInsert(_ recording: [AudioSegment], id: UUID) async {
        do {
            try Task.checkCancellation()
            let text = try await transcriber.transcribe(recording)
            try Task.checkCancellation()
            guard !text.isEmpty else {
                report("No speech heard")
                return
            }
            lastText = text
            // From here Esc is too late, and must not cut short restoring the clipboard.
            pending[id] = nil
            if await TextInserter.insert(text) == .copiedOnly {
                notice = "Copied. Press ⌘V to paste"
                show(.copied)
            }
        } catch {
            // Whatever the error, a cancelled dictation needs no explanation.
            if !Task.isCancelled { report("Transcription failed: \(error.localizedDescription)") }
        }
    }

    private func cancelTranscriptions() {
        for work in pending.values { work.cancel() }
        pending = [:]
    }

    // MARK: Pill

    private func report(_ text: String) {
        notice = text
        show(.message(text))
    }

    private func show(_ newMessage: PillState?) {
        messageTimeout?.cancel()
        message = newMessage
        guard newMessage != nil else { return }
        messageTimeout = Task {
            try? await Task.sleep(for: Self.messageDuration)
            if !Task.isCancelled { message = nil }
        }
    }

    private func stateChanged() {
        onChange?()
        updatePill()
    }

    private func updatePill() {
        onPillUpdate?(pillState, isRecording ? recorder.level : 0)
    }

    private var pillState: PillState {
        // Wait for the minimum hold, so that normal Right Command shortcuts do not flash the pill.
        if let session, session.isHandsFree || session.duration >= HotkeyStateMachine.minimumHold {
            if let reason = session.blockedReason { return .message(reason) }
            return .listening(
                isHandsFree: session.isHandsFree, time: Self.time(after: session.duration), text: preview?.text)
        }
        if let message { return message }
        return pending.isEmpty ? .hidden : .transcribing
    }

    static func time(after duration: TimeInterval) -> PillState.Time? {
        let remaining = maximumRecording - duration
        if remaining <= countdownLength { return .remaining(max(0, Int(remaining.rounded(.up)))) }
        return duration >= elapsedDelay ? .elapsed(Int(duration)) : nil
    }
}
