import Combine
import Foundation

/// What the user chose in the settings window and the menu. Every change is saved at once.
@MainActor
final class AppSettings: ObservableObject {
    @Published var dictateKey: DictateKey {
        didSet { defaults.set(dictateKey.rawValue, forKey: Key.dictateKey) }
    }
    @Published var allowsHandsFree: Bool {
        didSet { defaults.set(allowsHandsFree, forKey: Key.allowsHandsFree) }
    }
    /// Nil for the system default.
    @Published var microphoneID: String? {
        didSet { defaults.set(microphoneID, forKey: Key.microphoneID) }
    }
    /// Shows the words in the pill while you speak.
    @Published var showsLiveText: Bool {
        didSet { defaults.set(showsLiveText, forKey: Key.showsLiveText) }
    }

    /// Changing one of these loses what the user chose.
    private enum Key {
        static let dictateKey = "dictateKey"
        static let allowsHandsFree = "allowsHandsFree"
        static let microphoneID = "microphoneID"
        static let showsLiveText = "showLiveText"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        dictateKey = defaults.string(forKey: Key.dictateKey).flatMap(DictateKey.init) ?? .rightCommand
        allowsHandsFree = defaults.object(forKey: Key.allowsHandsFree) as? Bool ?? true
        microphoneID = defaults.string(forKey: Key.microphoneID)
        showsLiveText = defaults.object(forKey: Key.showsLiveText) as? Bool ?? true
    }
}
