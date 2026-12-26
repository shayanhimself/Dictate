import AppKit
import Carbon.HIToolbox

/// Watches the dictate key and Esc in any app.
///
/// It only observes events and never blocks them, so shortcuts such as
/// Right Command + C keep working. macOS delivers these events only after the
/// user allows Accessibility.
@MainActor
final class HotkeyMonitor {
    /// How long the key must look released, with no release event, before we believe it was missed.
    private static let missedReleaseDelay: TimeInterval = 0.25

    var onEvent: ((HotkeyStateMachine.Output) -> Void)?
    var key = DictateKey.rightCommand {
        didSet {
            isDown = false
            looksReleasedSince = nil
            reset()
        }
    }
    var allowsHandsFree: Bool {
        get { machine.allowsHandsFree }
        set { machine.allowsHandsFree = newValue }
    }
    private var machine = HotkeyStateMachine()
    private var monitors: [Any] = []

    private var isDown = false
    private var pressTime: TimeInterval = 0
    private var inputCountAtPress: UInt32 = 0
    private var looksReleasedSince: TimeInterval?

    func start() {
        guard monitors.isEmpty else { return }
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

    /// Forget the current gesture, because dictation ended for another reason.
    func reset() { machine.reset() }

    /// Call this regularly while dictating. It notices a release that sent no event, for
    /// example because the screen locked, and shortcuts that macOS keeps to itself.
    func poll() {
        guard isDown else { return }
        if sawOtherInput { send(.otherInput, at: Self.now) }

        guard !NSEvent.modifierFlags.contains(key.modifier) else {
            looksReleasedSince = nil
            return
        }
        // The release event may only be queued, so give it time to arrive with its exact time.
        let since = looksReleasedSince ?? Self.now
        looksReleasedSince = since
        if Self.now - since >= Self.missedReleaseDelay { keyChanged(isDown: false, at: since) }
    }

    /// Reads the key directly. Used before Accessibility is allowed, when no events arrive.
    func pollWithoutAccess() {
        let isDown = CGEventSource.keyState(.combinedSessionState, key: key.keyCode)
        keyChanged(isDown: isDown, at: Self.now)
    }

    func handle(_ event: NSEvent) {
        // Our own paste must not cancel a dictation that has already started.
        if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == TextInserter.eventTag { return }

        if event.type == .flagsChanged, event.keyCode == key.keyCode {
            let isDown = event.modifierFlags.rawValue & key.deviceBit != 0
            // Two presses in a row: a release was missed, for example while the screen was locked.
            if isDown { keyChanged(isDown: false, at: event.timestamp) }
            if isDown, !event.modifierFlags.isDisjoint(with: key.otherModifiers) { return }
            keyChanged(isDown: isDown, at: event.timestamp)
        } else if event.type == .keyDown, event.keyCode == UInt16(kVK_Escape) {
            send(.escape, at: event.timestamp)
        } else {
            // Any other key or a click means the dictate key is part of a normal shortcut.
            send(.otherInput, at: event.timestamp)
        }
    }

    private func keyChanged(isDown: Bool, at time: TimeInterval) {
        guard isDown != self.isDown else { return }
        self.isDown = isDown
        looksReleasedSince = nil
        if isDown {
            pressTime = time
            inputCountAtPress = Self.inputCount
            send(.down, at: time)
        } else {
            if sawOtherInput { send(.otherInput, at: time) }
            send(.up, at: time)
        }
    }

    private func send(_ input: HotkeyStateMachine.Input, at time: TimeInterval) {
        if let output = machine.handle(input, at: time) { onEvent?(output) }
    }

    // MARK: Shortcuts that send no event

    /// System shortcuts such as Command-Tab may never reach event monitors, but they still
    /// count as key presses. Our own paste might count too, so ignore the counters after one.
    private var sawOtherInput: Bool {
        Self.inputCount != inputCountAtPress && TextInserter.lastPasteTime < pressTime
    }

    private static var inputCount: UInt32 {
        [CGEventType.keyDown, .leftMouseDown, .rightMouseDown].reduce(0) {
            $0 &+ CGEventSource.counterForEventType(.hidSystemState, eventType: $1)
        }
    }

    /// The same clock as `NSEvent.timestamp`.
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}
