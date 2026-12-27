import AppKit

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
