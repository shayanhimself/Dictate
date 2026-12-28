import AppKit
import Carbon.HIToolbox

/// Watches the shortcut and Esc in any app.
///
/// With the Accessibility permission it observes key events and never blocks them, so shortcuts such as
/// Right Command + C keep working. Without it, it reads only whether the dictate key is down, and claims Esc
/// while dictating. A combination is registered with macOS in both cases.
@MainActor
final class HotkeyMonitor {
    /// How long the key must look released, with no release event, before we believe it was missed.
    private static let missedReleaseDelay: TimeInterval = 0.25

    var onEvent: ((HotkeyStateMachine.Output) -> Void)?
    var shortcut = Shortcut.key(.rightCommand) { didSet { startOver() } }
    var allowsHandsFree: Bool {
        get { machine.allowsHandsFree }
        set { machine.allowsHandsFree = newValue }
    }
    /// Whether the app has the Accessibility permission. Changing it does not end the current gesture.
    var receivesEvents = false { didSet { if receivesEvents != oldValue { connect() } } }
    /// Ignores the shortcut, for example while the user chooses another one.
    var isPaused = false { didSet { if isPaused != oldValue { startOver() } } }
    /// Whether there is something for Esc to discard.
    var isDictating = false { didSet { if isDictating != oldValue { updateEscape() } } }
    /// macOS did not accept the combination, so it does nothing.
    private(set) var isRefused = false

    private var machine = HotkeyStateMachine()
    private var isStarted = false

    private var monitors: [Any] = []
    private var keyReader: KeyReader?
    private var combination: SystemShortcut?
    private var escapes: [SystemShortcut] = []

    private var isDown = false
    private var pressTime: TimeInterval = 0
    private var inputCountAtPress: UInt32 = 0
    private var looksReleasedSince: TimeInterval?
    /// The state of a combination's key can be read, because it was seen down during this press.
    private var sawCombinationDown = false
    private var lastReading = KeyReading(isDown: false, hasOtherModifiers: false, inputCount: 0)

    func start() {
        isStarted = true
        connect()
    }

    /// Forget the current gesture, because dictation ended for another reason.
    func reset() { machine.reset() }

    private func startOver() {
        isDown = false
        looksReleasedSince = nil
        machine.needsDoubleTap = shortcut.needsDoubleTap
        reset()
        connect()
    }

    // MARK: Where key presses come from

    private func connect() {
        disconnect()
        guard isStarted, !isPaused else { return }
        switch shortcut {
        case .combination(let keys):
            combination = SystemShortcut(keys) { [weak self] in self?.keyChanged(isDown: $0, at: $1) }
            isRefused = combination == nil
        case .key(let key):
            if !receivesEvents { startReading(key) }
        }
        if receivesEvents { addMonitors() }
        updateEscape()
    }

    private func disconnect() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        keyReader?.stop()
        keyReader = nil
        combination = nil
        escapes = []
        isRefused = false
    }

    private func addMonitors() {
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }) {
            monitors.append(local)
        }
    }

    private func startReading(_ key: DictateKey) {
        lastReading = .now(key)
        // A key that was down before the permission was removed may have been released since.
        if isDown { lastReading.isDown = true }
        keyReader = KeyReader(key, after: lastReading) { [weak self] in self?.handle($0, at: $1) }
    }

    /// Without key events, Esc can only be noticed by claiming it, which keeps it from the app in front.
    private func updateEscape() {
        guard isStarted, !isPaused, !receivesEvents, isDictating else {
            escapes = []
            return
        }
        guard escapes.isEmpty else { return }
        var modifiers: [NSEvent.ModifierFlags] = [[]]
        // While a combination is held, Esc comes with its modifiers. With a single key it is noticed as another key.
        if case .combination(let keys) = shortcut, !keys.modifiers.isEmpty { modifiers.append(keys.modifiers) }
        escapes = modifiers.compactMap {
            SystemShortcut(KeyCombination(keyCode: UInt16(kVK_Escape), modifiers: $0, keyName: "Esc")) {
                [weak self] isDown, time in
                if isDown { self?.send(.escape, at: time) }
            }
        }
    }

    // MARK: Key presses

    /// Call this regularly while dictating. It notices a release that sent no event, for
    /// example because the screen locked, and shortcuts that macOS keeps to itself.
    func poll() {
        guard isDown else { return }
        if sawOtherInput { send(.otherInput, at: Self.now) }

        let looksDown: Bool
        switch shortcut {
        case .key(let key):
            // The key reader notices every release by itself.
            guard receivesEvents else { return }
            looksDown = NSEvent.modifierFlags.contains(key.modifier)
        case .combination(let keys):
            looksDown = CGEventSource.keyState(.combinedSessionState, key: keys.keyCode)
            if looksDown { sawCombinationDown = true }
            guard sawCombinationDown else { return }
        }
        guard !looksDown else {
            looksReleasedSince = nil
            return
        }
        // The release event may only be queued, so give it time to arrive with its exact time.
        let since = looksReleasedSince ?? Self.now
        looksReleasedSince = since
        if Self.now - since >= Self.missedReleaseDelay { keyChanged(isDown: false, at: since) }
    }

    /// With the permission: any key press or click.
    func handle(_ event: NSEvent) {
        // Our own paste must not cancel a dictation that has already started.
        if SyntheticInput.sent(event) { return }

        if event.type == .keyDown, event.keyCode == UInt16(kVK_Escape) {
            send(.escape, at: event.timestamp)
            return
        }
        // Other keys do not cancel a combination, and it does not arrive here itself.
        guard case .key(let key) = shortcut else { return }
        if event.type == .flagsChanged, event.keyCode == key.keyCode {
            let isDown = event.modifierFlags.rawValue & key.deviceBit != 0
            // Two presses in a row: a release was missed, for example while the screen was locked.
            if isDown { keyChanged(isDown: false, at: event.timestamp) }
            if isDown, !event.modifierFlags.isDisjoint(with: key.otherModifiers) { return }
            keyChanged(isDown: isDown, at: event.timestamp)
        } else {
            // Any other key or a click means the dictate key is part of a normal shortcut.
            send(.otherInput, at: event.timestamp)
        }
    }

    /// Without the permission: something changed about the dictate key.
    func handle(_ reading: KeyReading, at time: TimeInterval) {
        let last = lastReading
        lastReading = reading
        let addedModifier = last.isDown && reading.isDown && reading.hasOtherModifiers && !last.hasOtherModifiers
        if addedModifier || reading.inputCount != last.inputCount { send(.otherInput, at: time) }

        guard reading.isDown != last.isDown else { return }
        if reading.isDown, reading.hasOtherModifiers { return }
        keyChanged(isDown: reading.isDown, at: time)
    }

    private func keyChanged(isDown: Bool, at time: TimeInterval) {
        guard isDown != self.isDown else { return }
        self.isDown = isDown
        looksReleasedSince = nil
        sawCombinationDown = false
        if isDown {
            pressTime = time
            inputCountAtPress = KeyReading.currentInputCount
            send(.down, at: time)
        } else {
            if sawOtherInput { send(.otherInput, at: time) }
            send(.up, at: time)
        }
    }

    private func send(_ input: HotkeyStateMachine.Input, at time: TimeInterval) {
        if let output = machine.handle(input, at: time) { onEvent?(output) }
    }

    /// System shortcuts such as Command-Tab may never reach event monitors, but they still
    /// count as key presses. Our own paste might count too, so ignore the counters after one.
    private var sawOtherInput: Bool {
        // The key reader compares the counters itself, and a combination counts as a key press too.
        guard receivesEvents, case .key = shortcut else { return false }
        return KeyReading.currentInputCount != inputCountAtPress && SyntheticInput.lastTime < pressTime
    }

    /// The same clock as `NSEvent.timestamp`.
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}
