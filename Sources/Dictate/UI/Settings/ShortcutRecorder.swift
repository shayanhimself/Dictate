import AppKit
import Carbon.HIToolbox

/// Lets the user choose a combination by pressing it.
@MainActor
final class ShortcutRecorder: ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var problem: String?

    private let settings: AppSettings
    private let dictation: DictationController
    private var monitor: Any?

    init(settings: AppSettings, dictation: DictationController) {
        self.settings = settings
        self.dictation = dictation
    }

    func start() {
        guard !isRecording else { return }
        problem = nil
        isRecording = true
        // Also releases the current combination, so that it can be pressed here again.
        dictation.isChoosingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return nil
        }
    }

    func stop() {
        guard isRecording else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
        dictation.isChoosingShortcut = false
    }

    private func handle(_ event: NSEvent) {
        guard !event.isARepeat else { return }
        let combination = KeyCombination(event)
        if event.keyCode == UInt16(kVK_Escape), combination == nil {
            stop()
            return
        }
        guard let combination else {
            problem = "Press a key together with ⌃, ⌥, ⇧ or ⌘, or a function key."
            return
        }
        if SystemShortcut.isAccepted(combination) {
            problem =
                SystemShortcut.isUsedByMacOS(combination)
                ? "macOS also uses \(combination.name). If Dictate does not react to it, choose another." : nil
            settings.shortcut = .combination(combination)
        } else {
            problem = "macOS does not accept \(combination.name), so the shortcut is still \(settings.shortcut.name)."
        }
        stop()
    }
}
