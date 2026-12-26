import AppKit
import SwiftUI

/// The settings window, with one toolbar tab per section.
@MainActor
final class SettingsWindow: NSWindow {
    private static let size = NSSize(width: 520, height: 420)

    init(controller: DictationController) {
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
        add("General", "gearshape", GeneralSettings(controller: controller))
        add("Shortcut", "keyboard", ShortcutSettings(controller: controller))
        add("Words", "character.book.closed", WordSettings(customWords: controller.customWords))
        add("Models", "cpu", ModelSettings(controller: controller, customWords: controller.customWords))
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

extension NSMenu {
    /// Never visible, because Dictate has no Dock icon, but macOS needs it for ⌘C, ⌘V and ⌘W in the settings window.
    static func forShortcuts() -> NSMenu {
        let menu = NSMenu()
        for item in [
            NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"),
            NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z"),
            NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"),
            NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
            NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"),
            NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"),
            NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"),
        ] {
            menu.addItem(item)
        }
        let main = NSMenu()
        let edit = NSMenuItem()
        edit.submenu = menu
        main.addItem(edit)
        return main
    }
}
