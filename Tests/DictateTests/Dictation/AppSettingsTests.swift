import Foundation
import Testing

@testable import Dictate

@MainActor @Suite struct AppSettingsTests {
    /// Runs with settings that are kept apart from the user's own.
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        // A path, because a plain name would leave a file in the user's Preferences folder.
        let defaults = try #require(UserDefaults(suiteName: folder.appendingPathComponent("settings").path))
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(defaults)
    }

    @Test func startsWithTheDefaults() throws {
        try withDefaults { defaults in
            let settings = AppSettings(defaults: defaults)
            #expect(settings.shortcut == .key(.rightCommand))
            #expect(settings.allowsHandsFree)
            #expect(settings.microphoneID == nil)
            #expect(settings.showsLiveText)
        }
    }

    @Test func changesAreSaved() throws {
        try withDefaults { defaults in
            let settings = AppSettings(defaults: defaults)
            settings.shortcut = .key(.function)
            settings.allowsHandsFree = false
            settings.microphoneID = "microphone"
            settings.showsLiveText = false

            let next = AppSettings(defaults: defaults)
            #expect(next.shortcut == .key(.function))
            #expect(!next.allowsHandsFree)
            #expect(next.microphoneID == "microphone")
            #expect(!next.showsLiveText)

            next.microphoneID = nil
            #expect(AppSettings(defaults: defaults).microphoneID == nil)
        }
    }

    @Test func combinationIsSaved() throws {
        try withDefaults { defaults in
            let combination = KeyCombination(keyCode: 49, modifiers: [.control, .option], keyName: "Space")
            AppSettings(defaults: defaults).shortcut = .combination(combination)
            #expect(AppSettings(defaults: defaults).shortcut == .combination(combination))

            defaults.set("something else", forKey: "dictateKey")
            #expect(AppSettings(defaults: defaults).shortcut == .key(.rightCommand))
        }
    }

    /// Settings from earlier versions must still be found.
    @Test func readsTheStoredNames() throws {
        try withDefaults { defaults in
            defaults.set("rightOption", forKey: "dictateKey")
            defaults.set(false, forKey: "allowsHandsFree")
            defaults.set("microphone", forKey: "microphoneID")
            defaults.set(false, forKey: "showLiveText")
            let settings = AppSettings(defaults: defaults)
            #expect(settings.shortcut == .key(.rightOption))
            #expect(!settings.allowsHandsFree)
            #expect(settings.microphoneID == "microphone")
            #expect(!settings.showsLiveText)
        }
    }
}
