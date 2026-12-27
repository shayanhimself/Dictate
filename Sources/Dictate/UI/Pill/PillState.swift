enum PillState: Equatable {
    /// In whole seconds.
    enum Time: Equatable { case elapsed(Int), remaining(Int) }

    case hidden
    /// `finishKey` is the shortcut to tap in hands-free mode, or nil during a hold.
    /// `text` is nil when live text is off.
    case listening(finishKey: Shortcut?, time: Time?, text: [String]?)
    case transcribing
    case pasted
    case copied
    case message(String)

    var isListening: Bool { if case .listening = self { true } else { false } }
    /// A small pill with a short message, and no voice bars.
    var isNote: Bool { !isListening && self != .transcribing && self != .hidden }
}
