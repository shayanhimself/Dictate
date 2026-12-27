# Dictate

Hold **Right ⌘** in any Mac app, speak, let go. Then press ⌘V, or let Dictate [paste for you](#automatic-paste).

For long dictation, **double-tap Right ⌘** to talk hands-free, then tap it once to finish.

Speech recognition runs inside the app. No account, no server. Data stays local.

Needs Apple Silicon and macOS 14 or later.

<img src="docs/screenshots/pill.png" width="480" alt="The pill while listening, with live text, while transcribing, and after pasting">

## Models

Every model is open and runs on your Mac.

| Layer | Model | Runs with | Parameters | Download | Licence | Status |
|---|---|---|---|---|---|---|
| Speech to text | [Parakeet Ultra](https://huggingface.co/FluidInference/parakeet-ultra-coreml) | [FluidAudio](https://github.com/FluidInference/FluidAudio) (Core ML) | 0.6 billion | ~555 MB | CC-BY-4.0 | In use |
| Custom words (optional, for names it mishears) | [Parakeet CTC 110M](https://huggingface.co/FluidInference/parakeet-ctc-110m-coreml) | FluidAudio (Core ML) | 0.11 billion | ~90 MB | CC-BY-4.0 | In use, only if you add words |

## Build

```bash
./scripts/build-app.sh
./scripts/restart-app.sh  # quits Dictate, rebuilds it and opens it
```

The app is written to `~/Applications/Dictate.app`, replacing the one there.

### Signing

This matters only if you use [automatic paste](#automatic-paste). Without a certificate the app is signed ad-hoc,
and it loses its Accessibility access after each rebuild: remove the old Dictate entry from the page for your macOS
version, then add the new one.
To avoid that, make a certificate once:

1. In Keychain Access, choose Certificate Assistant > Create a Certificate. Name it `Dictate`, with
   identity type Self-Signed Root and certificate type Code Signing.
2. Build as usual. `build-app.sh` uses the certificate named `Dictate` if there is one. To use another, set
   `SIGN_IDENTITY` to its name.

## Set up

Needs Apple's Command Line Tools with Swift 6.2 or later (check with `swift --version`), not full Xcode.
If they are missing, `xcode-select --install` installs them.

```bash
git clone git@github.com:shayanhimself/Dictate.git
cd Dictate
./scripts/build-app.sh
open ~/Applications/Dictate.app
```

To update later: run `git pull`, then `./scripts/restart-app.sh`.

## Permissions

- **Microphone**: to hear you. Audio stays in memory and is never saved. This is the only one Dictate needs.
- **Accessibility** (optional): to paste the text for you.

### Automatic paste


| | Without Accessibility | With Accessibility |
|---|---|---|
| The text | Is copied, and you press ⌘V. It stays on the clipboard | Is pasted, and the clipboard is then restored |
| Right ⌘ | Dictate reads whether that one key is down | Dictate watches key events |
| Esc while dictating | Reaches only Dictate | Also reaches the app in front |


Everything else is the same. To turn it on, click **Turn On…** next to **Paste automatically** in
**Settings > General**, which opens the right page. 

Giving or removing the Accessibility permission takes effect within seconds,
without a restart.

The name and place of this permission depend on your macOS version (Apple menu > About This Mac). It is always
under **System Settings > Privacy & Security**:

| macOS | Page | What to do |
|---|---|---|
| 26 or earlier | **Accessibility** | Turn on Dictate |
| 27.0 to 27.2 | **Device Control and Data Access** | Turn on Dictate |
| 27.3 or later | **System & App Protection Override** | Add Dictate yourself, as below |

If Dictate is not in the list, add it with **+**.

On macOS 27.3 or later, the Accessibility page lists only assistive apps, such as screen readers. To add Dictate:

1. Open **System & App Protection Override** and click **+**.
2. Choose `Dictate.app`.
3. Choose **Bypass System Protections** (**Override System Protections** in some versions). With **Choose Apps**,
   Dictate works as without the permission.
4. Read and confirm the warnings, then enter your password.

This permission is broad: it lets an app see the screen, read every key press and control other apps. Dictate uses it
only for its shortcut and for pasting. Access you gave before updating to 27.3 stays in place.

See [Apple's guide](https://support.apple.com/en-us/149699) for more about this permission.

## Behaviour

Right ⌘ is the default shortcut. **Settings > Shortcut** can change it and turn hands-free off:

- **A single key**: Right ⌘, Right ⌥ or Fn.
- **A key combination**, such as ⌃⌥D, or a function key such as F5. While Dictate runs, it does nothing in other apps.

The rest is described for Right ⌘:

- **Hold**: records while Right ⌘ is down. Holds under 0.3 s are ignored. Pressing any other key or
  clicking cancels, so Right ⌘ + C still works. With a key combination, only Esc cancels.
- **Hands-free**: double-tap Right ⌘ to start, tap once to finish. Typing, clicking and shortcuts do not
  stop it. The text goes to wherever the cursor is when you finish.
- **Esc** discards the recording and any transcription in progress.
- 25 European languages, detected automatically.

## Custom words

Add names that Dictate gets wrong in **Settings > Words**. With an empty list nothing extra is downloaded or run.

<img src="docs/screenshots/settings-words.png" width="420" alt="The Words tab in Settings, with a list of custom words">

- After Parakeet Ultra writes the text, a second model compares the audio with your words and corrects the text.
- **Sounds like** lists other spellings to look for. **Never replace** protects ordinary words that sound
  similar, such as "queen" for "Qwen".
- Words need at least 3 letters.
- The second model only knows English. In other languages, only the exact "sounds like" spellings are replaced.
- Import and Export let you back up or share the list.

### Edit the list as a file

The list is a JSON file, so you or an agent can edit it without opening Settings:

```
~/Library/Application Support/Dictate/words.json
```

```json
[
  { "word": "Vitest" },
  { "word": "Supabase", "aliases": ["Superbase"], "neverReplace": ["super base"] },
  { "word": "Qwen", "aliases": ["Quen"], "neverReplace": ["queen"] }
]
```

| Field | Needed | Meaning |
|---|---|---|
| `word` | Yes | The correct spelling, at least 3 letters |
| `aliases` | No | "Sounds like": other spellings to look for |
| `neverReplace` | No | Ordinary words that must never become this word |

- Create the file if it does not exist yet.
- Dictate uses changes as soon as the file is saved. No restart is needed.
- If the file has a mistake, Dictate keeps using the last good list and shows the problem in **Settings > Words**.

## Tests

```bash
swift test
```

To measure custom words, record the sentences in `Tests/CustomWords/sentences.tsv` and save them in
`Tests/CustomWords/recordings` as `01.m4a`, `02.m4a` and so on. The script reports how many misheard words
were fixed and how many words were wrongly changed.

```bash
./scripts/test-words.sh        # your recordings
./scripts/test-words.sh --say  # a computer voice, for a quick check
```
