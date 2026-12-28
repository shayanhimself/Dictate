import AppKit

/// What can be known about a key without any permission.
struct KeyReading: Equatable, Sendable {
    var isDown: Bool
    /// Another modifier is down too, as in a normal shortcut.
    var hasOtherModifiers: Bool
    /// How many keys and clicks there have been, without knowing which.
    var inputCount: UInt32

    static func now(_ key: DictateKey) -> KeyReading {
        let flags = NSEvent.ModifierFlags(
            rawValue: UInt(CGEventSource.flagsState(.combinedSessionState).rawValue))
        return KeyReading(
            isDown: isDown(key), hasOtherModifiers: !flags.isDisjoint(with: key.otherModifiers),
            inputCount: currentInputCount)
    }

    static func isDown(_ key: DictateKey) -> Bool {
        switch key {
        case .leftCommand, .rightCommand, .rightOption:
            // Not by key code: macOS then never reports them, and takes Right ⌘ for Left ⌘.
            UInt(CGEventSource.flagsState(.combinedSessionState).rawValue) & key.deviceBit != 0
        case .function:
            CGEventSource.keyState(.combinedSessionState, key: key.keyCode)
        }
    }

    static var currentInputCount: UInt32 {
        [CGEventType.keyDown, .leftMouseDown, .rightMouseDown].reduce(0) {
            $0 &+ CGEventSource.counterForEventType(.hidSystemState, eventType: $1)
        }
    }
}

/// Reads whether one key is down, many times a second. It reads no other key.
@MainActor
final class KeyReader {
    private static let interval = DispatchTimeInterval.milliseconds(20)
    private static let leeway = DispatchTimeInterval.milliseconds(4)

    private let timer: any DispatchSourceTimer
    /// Stops macOS from slowing the timer down while another app is in front.
    private let activity: any NSObjectProtocol

    /// - Parameters:
    ///   - first: the reading to compare the next one with.
    ///   - onChange: gets the time on the same clock as `NSEvent.timestamp`.
    init(
        _ key: DictateKey, after first: KeyReading,
        onChange: @escaping @MainActor @Sendable (KeyReading, TimeInterval) -> Void
    ) {
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Reading the dictate key")
        // Not on the main queue, which starting the microphone can block for longer than a quick tap takes.
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "KeyReader", qos: .userInteractive))
        self.timer = timer
        // Unsafe only because the compiler cannot see that nothing but the timer's queue uses it.
        nonisolated(unsafe) var last = first
        // `@Sendable`, or it would belong to the main actor and crash on the timer's queue.
        timer.setEventHandler { @Sendable in
            // Almost always the key is up and stays up, so ask for nothing else.
            guard last.isDown || KeyReading.isDown(key) else { return }
            let reading = KeyReading.now(key)
            guard reading != last else { return }
            last = reading
            let time = ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async {
                // It may have been stopped since.
                guard !timer.isCancelled else { return }
                MainActor.assumeIsolated { onChange(reading, time) }
            }
        }
        timer.schedule(deadline: .now(), repeating: Self.interval, leeway: Self.leeway)
        timer.resume()
    }

    func stop() {
        timer.cancel()
        ProcessInfo.processInfo.endActivity(activity)
    }
}
