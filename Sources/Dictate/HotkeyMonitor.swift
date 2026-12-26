import AppKit

/// Watches for Right Command being held on its own, in any app.
///
/// It only observes events and never blocks them, so shortcuts such as
/// Right Command + C keep working. macOS delivers these events only after the
/// user allows Accessibility.
@MainActor
final class HotkeyMonitor {
    enum Event { case pressed, released, cancelled }

    private static let rightCommandKeyCode: UInt16 = 54
    /// Device-specific bit for the right Command key (NX_DEVICERCMDKEYMASK).
    private static let rightCommandBit: UInt = 0x10

    var onEvent: ((Event) -> Void)?
    private var monitors: [Any] = []
    private var isHeld = false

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

    /// The release can be missed, for example when the screen locks. Call this
    /// while recording to notice that the key is no longer down.
    func checkForMissedRelease() {
        if isHeld, !NSEvent.modifierFlags.contains(.command) {
            isHeld = false
            onEvent?(.released)
        }
    }

    private func handle(_ event: NSEvent) {
        guard event.type == .flagsChanged else {
            // Any other key or a click means Right Command is part of a normal shortcut.
            cancel()
            return
        }
        guard event.keyCode == Self.rightCommandKeyCode else {
            cancel()
            return
        }
        let isDown = event.modifierFlags.rawValue & Self.rightCommandBit != 0
        if isDown, !isHeld {
            let others: NSEvent.ModifierFlags = [.shift, .control, .option]
            guard event.modifierFlags.isDisjoint(with: others) else { return }
            isHeld = true
            onEvent?(.pressed)
        } else if !isDown, isHeld {
            isHeld = false
            onEvent?(.released)
        }
    }

    private func cancel() {
        guard isHeld else { return }
        isHeld = false
        onEvent?(.cancelled)
    }
}
