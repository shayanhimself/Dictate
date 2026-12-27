import Foundation
import Testing

@testable import Dictate

@MainActor @Suite struct CustomWordCorrectorTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    @Test func emptyListNeedsNoModel() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let list = CustomWordList(file: folder.appendingPathComponent("words.json"))
        let corrector = CustomWordCorrector(list: list)
        list.start()
        #expect(corrector.modelState == .off)
        let transcript = Transcript(text: "Zest and", timings: [], samples: [])
        #expect(await corrector.correct(transcript) == "Zest and")
    }

    @Test func wordsTooShortForTheModelStillReplaceSpellingsInOtherLanguages() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let list = CustomWordList(file: folder.appendingPathComponent("words.json"))
        let corrector = CustomWordCorrector(list: list)
        list.change { $0.append(CustomWord(word: "C#", aliases: ["c scharf"])) }
        #expect(corrector.modelState == .off)
        let transcript = Transcript(text: "Bitte öffne die Datei für c scharf", timings: [], samples: [])
        #expect(await corrector.correct(transcript) == "Bitte öffne die Datei für C#")
    }
}
