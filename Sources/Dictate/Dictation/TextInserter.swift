import AppKit
import Carbon.HIToolbox

/// Puts text at the cursor of the frontmost app by pasting it, or on the clipboard for the user to paste.
@MainActor
enum TextInserter {
    /// Asks clipboard managers not to keep the text (nspasteboard.org convention).
    private static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
    private static let vKeyCode = CGKeyCode(kVK_ANSI_V)

    /// - Parameters:
    ///   - pastes: false to leave the text on the clipboard.
    ///   - onOutcome: called as soon as the text is pasted or copied, before the clipboard is restored.
    static func insert(_ text: String, pastes: Bool, onOutcome: (DictationOutcome) -> Void) async {
        // Secure input is on while a password field has focus. Never type there.
        guard pastes, !IsSecureEventInputEnabled() else {
            copy(text)
            onOutcome(.copied)
            return
        }

        let pasteboard = NSPasteboard.general
        let saved = snapshot(of: pasteboard)
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        pasteboard.setString("", forType: transientType)
        let ourChange = pasteboard.changeCount

        SyntheticInput.press(vKeyCode, flags: .maskCommand)
        onOutcome(.pasted)

        // The target app reads the clipboard a moment later, so wait before restoring it.
        try? await Task.sleep(for: .milliseconds(800))
        // Leave the clipboard alone if something else was copied meanwhile.
        if pasteboard.changeCount == ourChange {
            pasteboard.clearContents()
            pasteboard.writeObjects(saved)
        }
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private static func snapshot(of pasteboard: NSPasteboard) -> [NSPasteboardItem] {
        (pasteboard.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }
}
