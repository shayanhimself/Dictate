import AppKit

/// Creates the parts of the app and connects them. No other code needs to know how they fit together.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private let wordList = CustomWordList()
    private let corrector: CustomWordCorrector
    private let models: ModelLibrary
    private let dictation: DictationController

    private lazy var settingsWindow = SettingsWindow(
        settings: settings, dictation: dictation, wordList: wordList, corrector: corrector, models: models)
    private var statusMenu: StatusMenu?
    private var pillPresenter: PillPresenter?

    override init() {
        let transcriber = Transcriber()
        corrector = CustomWordCorrector(list: wordList)
        models = ModelLibrary(transcriber: transcriber, corrector: corrector)
        dictation = DictationController(
            settings: settings, models: models, transcriber: transcriber, corrector: corrector)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = .forShortcuts()
        statusMenu = StatusMenu(dictation: dictation, models: models, settings: settings) { [weak self] in
            self?.settingsWindow.show()
        }
        let pill = PillPanel()
        pillPresenter = PillPresenter(dictation: dictation) { pill.update($0, level: $1) }

        models.loadTranscription()
        wordList.start()
        dictation.start()
    }
}
