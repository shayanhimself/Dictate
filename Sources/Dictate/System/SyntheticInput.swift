import AppKit

/// Key presses that Dictate sends itself, marked so that it does not mistake them for the user's.
@MainActor
enum SyntheticInput {
    private static let tag: Int64 = 0x4469_6374

    /// When the last one was sent, on the same clock as `NSEvent.timestamp`.
    private(set) static var lastTime: TimeInterval = 0

    static func press(_ key: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .privateState)
        lastTime = ProcessInfo.processInfo.systemUptime
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: keyDown)
            event?.flags = flags
            event?.setIntegerValueField(.eventSourceUserData, value: tag)
            event?.post(tap: .cghidEventTap)
        }
    }

    static func sent(_ event: NSEvent) -> Bool {
        event.cgEvent?.getIntegerValueField(.eventSourceUserData) == tag
    }
}
