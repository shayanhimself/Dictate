# Agent rules

Read [README.md](README.md) first: it explains what this app is, which models it uses, and how to build it.

- **Never commit or push.** The user does both. Leave changes in the working tree and say what changed.

## Code

One Swift module, with a folder for each part. `Tests/DictateTests` has the same folders.

| Folder in `Sources/Dictate` | What it does |
|---|---|
| `App` | Starts the app. `AppDelegate` creates every part and connects them |
| `CommandLine` | The `--transcribe` and `--test-words` commands |
| `UI` | `MenuBar`, `Pill` and `Settings` |
| `Dictation` | From key press to pasted text, and the user's settings |
| `Hotkey` | Notices the shortcut, and what its presses mean |
| `Audio` | Records the microphone |
| `Speech` | `Transcription`, `CustomWords`, and the `Models` they need |
| `System` | macOS permissions, sent key presses, and file changes |

Rules that keep the parts separate:

- `UI` uses the other parts, but only `App` uses `UI`. `DictationController` publishes its state and events; the menu and
  the pill observe them.
- `Hotkey`, `Audio`, `Speech` and `System` do not use `Dictation`.
- A part gets what it needs through its `init`. Only `AppDelegate` and the commands create the long-lived objects.

## Icon 

The app icon is drawn by a script. After changing it, run `swift scripts/make-icon.swift` to write
`Support/AppIcon.icns` again.
