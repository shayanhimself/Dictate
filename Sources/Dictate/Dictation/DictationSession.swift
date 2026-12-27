import Foundation

/// What a press of the dictate key started.
struct DictationSession {
    static let maximumDuration: TimeInterval = 600

    let key: DictateKey
    /// Why nothing is being recorded, if dictation is not possible yet.
    let blockedReason: String?
    let start = Date()
    var isHandsFree = false

    var duration: TimeInterval { Date().timeIntervalSince(start) }
    /// False while it may still turn out to be a tap or a normal shortcut.
    var isCertain: Bool { isHandsFree || duration >= HotkeyStateMachine.minimumHold }
}
