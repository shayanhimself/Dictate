/// How a dictation ended.
enum DictationOutcome: Equatable {
    case pasted
    /// The text is only on the clipboard, because Dictate may not paste or the cursor is in
    /// a password field.
    case copied
    case failed(String)

    /// Nil if everything went as expected.
    var explanation: String? {
        switch self {
        case .pasted: nil
        case .copied: "Copied. Press ⌘V to paste"
        case .failed(let reason): reason
        }
    }
}
