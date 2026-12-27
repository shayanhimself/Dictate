import Combine
import Foundation

/// Runs dictation from key press to paste.
///
/// It knows nothing about the menu or the pill. They observe its state and `events`.
@MainActor
final class DictationController: ObservableObject {
    enum Event {
        /// Sent many times a second during a session, for what changes all the time: the duration, the voice
        /// and the live text.
        case tick
        /// The recording is over, and its text is on the way.
        case transcriptionStarted
        case ended(DictationOutcome)
        /// The key was released, but nothing could be recorded, for this reason.
        case blocked(String)
        /// Esc: everything was thrown away.
        case discarded
    }

    private static let tickInterval: TimeInterval = 1.0 / 20
    /// How often to look whether the user changed the Accessibility permission.
    private static let accessCheckInterval: TimeInterval = 2

    let events = PassthroughSubject<Event, Never>()

    @Published private(set) var session: DictationSession? { didSet { updateIsDictating() } }
    /// Recordings being transcribed or waiting for their turn.
    @Published private var pending: [UUID: Task<Void, Never>] = [:] { didSet { updateIsDictating() } }
    /// The outcome of the last dictation, if it needs explaining.
    @Published private(set) var notice: String?
    @Published private(set) var lastText: String?
    /// Whether Dictate has the Accessibility permission. Without it the user pastes the text.
    @Published private(set) var pastesText = false

    var isRecording: Bool { session != nil && session?.blockedReason == nil }
    var isTranscribing: Bool { !pending.isEmpty }
    /// Loudness of the voice, from 0 to 1.
    var level: Float { isRecording ? recorder.level : 0 }
    /// The words so far, or nil if live text is off.
    var liveText: [String]? { preview?.text }

    /// While the user presses a new shortcut in the settings, it must not start a dictation.
    var isChoosingShortcut = false {
        didSet {
            if isChoosingShortcut { finish() }
            hotkey.isPaused = isChoosingShortcut
        }
    }

    private let settings: AppSettings
    private let models: ModelLibrary
    private let transcriber: Transcriber
    private let corrector: CustomWordCorrector
    private let recorder = AudioRecorder()
    private let hotkey = HotkeyMonitor()

    private var settingsChanges: Set<AnyCancellable> = []
    private var preview: LivePreview?
    private var timer: Timer?
    /// Stops macOS from slowing the app down during a long dictation.
    private var activity: (any NSObjectProtocol)?
    private var lastWork: Task<Void, Never>?

    init(settings: AppSettings, models: ModelLibrary, transcriber: Transcriber, corrector: CustomWordCorrector) {
        self.settings = settings
        self.models = models
        self.transcriber = transcriber
        self.corrector = corrector
    }

    func start() {
        hotkey.onEvent = { [weak self] in self?.handle($0) }
        recorder.onInterrupted = { [weak self] in
            self?.hotkey.reset()
            self?.finish()
        }
        updateAccess()
        hotkey.start()
        followSettings()
        let accessTimer = Timer(timeInterval: Self.accessCheckInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateAccess() }
        }
        accessTimer.tolerance = Self.accessCheckInterval / 4
        RunLoop.main.add(accessTimer, forMode: .common)
        Task {
            await Permission.microphone.request()
            // Permissions belong to macOS, so observers do not hear about them by themselves.
            objectWillChange.send()
        }
    }

    // MARK: Setup

    /// Each setting arrives once now, and again whenever it changes.
    private func followSettings() {
        settings.$shortcut.sink { [weak self] in self?.use($0) }.store(in: &settingsChanges)
        settings.$allowsHandsFree.sink { [weak self] in self?.hotkey.allowsHandsFree = $0 }
            .store(in: &settingsChanges)
        settings.$microphoneID.sink { [weak self] in self?.recorder.microphoneID = $0 }
            .store(in: &settingsChanges)
        settings.$showsLiveText.sink { [weak self] isOn in if !isOn { self?.stopPreview() } }
            .store(in: &settingsChanges)
    }

    private func use(_ shortcut: Shortcut) {
        // The new shortcut could not finish a recording that the old one started.
        finish()
        hotkey.shortcut = shortcut
        notice = hotkey.isRefused ? "macOS does not accept \(shortcut.name). Choose another shortcut in Settings" : nil
    }

    /// Follows the Accessibility permission, which the user can change at any time.
    private func updateAccess() {
        let isGranted = Permission.accessibility.isGranted
        guard isGranted != pastesText else { return }
        // A dictation ends the way it began. But if the permission is gone, key events no longer arrive and
        // pasting fails, so the dictation can only be finished without it.
        if isGranted, session != nil || isTranscribing { return }
        pastesText = isGranted
        hotkey.receivesEvents = isGranted
    }

    private func updateIsDictating() { hotkey.isDictating = session != nil || isTranscribing }

    private var blockedReason: String? {
        if case .failed = models.transcriptionState { return "Speech model failed to load. See the Dictate menu." }
        if !Permission.microphone.isGranted { return "Allow Microphone in the Dictate menu" }
        if case .loading(let fraction) = models.transcriptionState {
            return "Preparing speech model…" + (fraction.map { " \(Int($0 * 100))%" } ?? "")
        }
        return nil
    }

    // MARK: Recording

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
            events.send(.discarded)
        }
    }

    private func begin() {
        if let blockedReason {
            session = DictationSession(shortcut: settings.shortcut, blockedReason: blockedReason)
        } else {
            do {
                // Start on key-down, not after the minimum hold, so the first word is not cut off.
                try recorder.start()
            } catch {
                end(.failed("Microphone error: \(error.localizedDescription)"))
                return
            }
            notice = nil
            if settings.showsLiveText { preview = LivePreview(recorder: recorder, transcriber: transcriber) }
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Dictating")
            // Created after the microphone starts, which can take a while, so that a
            // release waiting in the queue is handled before the pill appears.
            session = DictationSession(shortcut: settings.shortcut, blockedReason: nil)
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
        if session.blockedReason == nil, session.duration >= DictationSession.maximumDuration {
            hotkey.reset()
            finish()
        } else {
            events.send(.tick)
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
            events.send(.blocked(reason))
        } else if recording.isEmpty {
            end(.failed("No sound from the microphone"))
        } else {
            transcribe(recording)
        }
    }

    // MARK: Transcribing

    private func transcribe(_ recording: [AudioSegment]) {
        events.send(.transcriptionStarted)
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
            let transcript = try await transcriber.transcribe(recording)
            try Task.checkCancellation()
            let text = await corrector.correct(transcript)
            try Task.checkCancellation()
            guard !text.isEmpty else {
                end(.failed("No speech heard"))
                return
            }
            lastText = text
            // The permission may have been removed a moment ago.
            updateAccess()
            // Read before the dictation counts as over, because then it can change.
            let pastes = pastesText
            // From here Esc is too late, and must not cut short restoring the clipboard.
            pending[id] = nil
            await TextInserter.insert(text, pastes: pastes) { end($0) }
        } catch {
            // Whatever the error, a cancelled dictation needs no explanation.
            if !Task.isCancelled { end(.failed("Transcription failed: \(error.localizedDescription)")) }
        }
    }

    private func cancelTranscriptions() {
        for work in pending.values { work.cancel() }
        pending = [:]
    }

    private func end(_ outcome: DictationOutcome) {
        // Without the permission, copying is what normally happens.
        if let explanation = outcome.explanation, outcome != .copied || pastesText { notice = explanation }
        events.send(.ended(outcome))
    }
}
