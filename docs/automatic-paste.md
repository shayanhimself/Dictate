# Automatic paste

Without the Accessibility permission, Dictate copies the text and you press ⌘V. With it, Dictate pastes for you.

| | Without Accessibility | With Accessibility |
|---|---|---|
| The text | Is copied, and you press ⌘V. It stays on the clipboard | Is pasted, and the clipboard is then restored |
| Left ⌘ or another single key | Dictate reads whether that one key is down | Dictate watches key events |
| Esc while dictating | Reaches only Dictate | Also reaches the app in front |

Everything else is the same.

## Turn it on

Click **Turn On…** next to **Paste automatically** in **Settings > General**, which opens the right page.

Giving or removing the Accessibility permission takes effect within seconds, without a restart.

These steps are for macOS 27.3 or later, where the permission is called **System & App Protection Override**:

1. Open **System Settings > Privacy & Security > System & App Protection Override** and click **+**.
2. Choose `Dictate.app`.
3. Choose **Bypass System Protections** (**Override System Protections** in some versions). With **Choose Apps**,
   Dictate works as without the permission.
4. Read and confirm the warnings, then enter your password.

This permission is broad: it lets an app see the screen, read every key press and control other apps. Dictate uses it
only for its shortcut and for pasting.

See [Apple's guide](https://support.apple.com/en-us/149699) for more about this permission.

If you build Dictate yourself, [sign it](signing.md) so that it keeps the permission after each rebuild.
