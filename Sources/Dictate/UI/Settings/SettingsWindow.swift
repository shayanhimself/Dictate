import AppKit
import SwiftUI

/// The settings window, with one toolbar tab per section.
@MainActor
final class SettingsWindow: NSWindow {
    private static let size = NSSize(width: 520, height: 420)

    init(
        settings: AppSettings, dictation: DictationController, wordList: CustomWordList,
        corrector: CustomWordCorrector, models: ModelLibrary
    ) {
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.titled, .closable],
            backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        toolbarStyle = .preference

        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        func add(_ title: String, _ symbol: String, _ view: some View) {
            let content = NSHostingController(rootView: view.frame(width: Self.size.width, height: Self.size.height))
            content.preferredContentSize = Self.size
            let item = NSTabViewItem(viewController: content)
            item.label = title
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            tabs.addTabViewItem(item)
        }
        add("General", "gearshape", GeneralSettings(settings: settings, dictation: dictation))
        add(
            "Shortcut", "keyboard",
            ShortcutSettings(settings: settings, recorder: ShortcutRecorder(settings: settings, dictation: dictation)))
        add("Words", "character.book.closed", WordSettings(list: wordList, corrector: corrector))
        add("Models", "cpu", ModelSettings(models: models, corrector: corrector))
        contentViewController = tabs
        setContentSize(Self.size)
        title = "Dictate Settings"
        center()
    }

    func show() {
        NSApp.activate()
        makeKeyAndOrderFront(nil)
    }
}
