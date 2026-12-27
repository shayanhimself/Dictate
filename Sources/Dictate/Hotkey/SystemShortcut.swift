import AppKit
import Carbon.HIToolbox

/// A combination that macOS reports in any app, for as long as this object exists.
///
/// It needs no permission. The key press no longer reaches other apps.
@MainActor
final class SystemShortcut {
    private static let signature: OSType = 0x4469_6374
    private static var lastID: UInt32 = 0

    private let id: UInt32
    private let onChange: (_ isDown: Bool, _ time: TimeInterval) -> Void
    // Unsafe only because `deinit` is not isolated. The main actor owns this object, so it also ends there.
    private nonisolated(unsafe) var shortcut: EventHotKeyRef?
    private nonisolated(unsafe) var handler: EventHandlerRef?

    /// Nil if macOS refuses the combination.
    ///
    /// - Parameter onChange: gets the time on the same clock as `NSEvent.timestamp`.
    init?(_ combination: KeyCombination, onChange: @escaping (_ isDown: Bool, _ time: TimeInterval) -> Void) {
        Self.lastID += 1
        id = Self.lastID
        self.onChange = onChange

        let kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let installed = InstallEventHandler(
            GetEventDispatcherTarget(),
            { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                    MemoryLayout<EventHotKeyID>.size, nil, &id)
                let isDown = GetEventKind(event) == UInt32(kEventHotKeyPressed)
                let (number, time) = (id.id, GetEventTime(event))
                let shortcut = Unmanaged<SystemShortcut>.fromOpaque(context).takeUnretainedValue()
                return MainActor.assumeIsolated {
                    // Every shortcut has a handler, and each one is asked in turn.
                    guard shortcut.id == number else { return OSStatus(eventNotHandledErr) }
                    shortcut.onChange(isDown, time)
                    return noErr
                }
            }, kinds.count, kinds, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard installed == noErr else { return nil }

        let registered = RegisterEventHotKey(
            UInt32(combination.keyCode), combination.carbonModifiers,
            EventHotKeyID(signature: Self.signature, id: id), GetEventDispatcherTarget(), 0, &shortcut)
        guard registered == noErr, shortcut != nil else { return nil }
    }

    deinit {
        if let shortcut { UnregisterEventHotKey(shortcut) }
        if let handler { RemoveEventHandler(handler) }
    }

    /// False if macOS refuses the combination.
    static func isAccepted(_ combination: KeyCombination) -> Bool {
        SystemShortcut(combination, onChange: { _, _ in }) != nil
    }

    /// True for the shortcuts of macOS itself, such as ⌘Space for Spotlight. It accepts these too, but may not
    /// report them. Some do nothing on most Macs, such as ⌃⌥Space with only one keyboard layout.
    static func isUsedByMacOS(_ combination: KeyCombination) -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr,
            let shortcuts = list?.takeRetainedValue() as? [[String: Any]]
        else { return false }
        // The literal values of these constants, which Swift does not import.
        return shortcuts.contains {
            $0["kHISymbolicHotKeyEnabled"] as? Bool == true && $0["kHISymbolicHotKeyCode"] as? Int == Int(combination.keyCode)
                && $0["kHISymbolicHotKeyModifiers"] as? Int == Int(combination.carbonModifiers)
        }
    }
}

extension KeyCombination {
    fileprivate var carbonModifiers: UInt32 {
        let pairs: [(NSEvent.ModifierFlags, Int)] = [
            (.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey),
        ]
        return UInt32(pairs.reduce(0) { modifiers.contains($1.0) ? $0 | $1.1 : $0 })
    }
}
