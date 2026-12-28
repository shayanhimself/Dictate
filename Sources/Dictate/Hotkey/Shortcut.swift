/// What to hold or double-tap.
enum Shortcut: Hashable, Sendable {
    case key(DictateKey)
    case combination(KeyCombination)

    var name: String {
        switch self {
        case .key(let key): key.name
        case .combination(let combination): combination.name
        }
    }

    /// For VoiceOver.
    var spokenName: String {
        switch self {
        case .key(let key): key.spokenName
        case .combination(let combination): combination.spokenName
        }
    }

    /// Left ⌘ is part of most shortcuts, so holding it must not start the microphone each time.
    var needsDoubleTap: Bool { self == .key(.leftCommand) }

    // MARK: Stored in the settings

    init?(storedValue: String) {
        if let key = DictateKey(rawValue: storedValue) {
            self = .key(key)
        } else if let combination = KeyCombination(storedValue: storedValue) {
            self = .combination(combination)
        } else {
            return nil
        }
    }

    var storedValue: String {
        switch self {
        case .key(let key): key.rawValue
        case .combination(let combination): combination.storedValue
        }
    }
}
