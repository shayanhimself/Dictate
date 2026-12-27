# Dictate

Hold **Right ⌘** in any Mac app, speak, let go: the text appears at your cursor.
For long dictation, double-tap Right ⌘ to talk hands-free, then tap it once to finish.
Speech recognition runs inside the app. No account, no server. Data stays local.

Needs Apple Silicon and macOS 14 or later.

## Models

Every model is open and runs on your Mac.

| Layer | Model | Runs with | Parameters | Download | Licence | Status |
|---|---|---|---|---|---|---|
| Speech to text | [Parakeet Ultra](https://huggingface.co/FluidInference/parakeet-ultra-coreml) | [FluidAudio](https://github.com/FluidInference/FluidAudio) (Core ML) | 0.6 billion | ~615 MB | CC-BY-4.0 | In use |
| Custom words (optional, for names it mishears) | [Parakeet CTC 110M](https://huggingface.co/FluidInference/parakeet-ctc-110m-coreml) | FluidAudio (Core ML) | 0.11 billion | ~100 MB | CC-BY-4.0 | In use, only if you add words |
| Cleanup (fillers, repeats, self-corrections) | [Qwen3.5 2B](https://huggingface.co/Qwen/Qwen3.5-2B) or [4B](https://huggingface.co/Qwen/Qwen3.5-4B), 4-bit | [llama.cpp](https://github.com/ggml-org/llama.cpp), inside the app | 2 or 4 billion | ~1.3 or ~2.7 GB | Apache-2.0 | Maybe later |

## Build

```bash
./scripts/build-app.sh                 # downloads the model on first launch (about 615 MB)
./scripts/build-app.sh --bundle-model  # models inside the app; works with no internet
./scripts/restart-app.sh               # quits Dictate, rebuilds it and opens it; same options
```

The app is written to `dist/Dictate.app`. `--bundle-model` needs the model to be downloaded already.
The custom words model is included too if it is downloaded.

### Signing

Without a certificate the app is signed ad-hoc, and it loses its Accessibility access after each rebuild:
remove the old Dictate entry from the [page for your macOS version](#accessibility), then add the new one.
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
open dist/Dictate.app
```

The first build downloads FluidAudio from GitHub; the first launch downloads the model from Hugging Face.
To update later: run `git pull`, then `./scripts/restart-app.sh`.

## Permissions

- **Microphone**: to hear you. Audio stays in memory and is never saved.
- **Accessibility**: to notice Right ⌘ in other apps and to paste the text.

### Accessibility

The name and place of this permission depend on your macOS version (Apple menu > About This Mac). It is always
under **System Settings > Privacy & Security**:

| macOS | Page | What to do |
|---|---|---|
| 26 or earlier | **Accessibility** | Turn on Dictate |
| 27.0 to 27.2 | **Device Control and Data Access** | Turn on Dictate |
| 27.3 or later | **System & App Protection Override** | Add Dictate yourself, as below |

If Dictate is not in the list, add it with **+**.

On macOS 27.3 or later, the Accessibility page lists only assistive apps, such as screen readers, and macOS may not
ask you about Dictate. To add it:

1. Open **System & App Protection Override** and click **+**.
2. Choose `Dictate.app`.
3. Choose **Bypass System Protections** (**Override System Protections** in some versions). With **Choose Apps**,
   Dictate may not notice its key or may not paste.
4. Read and confirm the warnings, then enter your password.

This permission is broad: it lets an app see the screen, read every key press and control other apps. Dictate uses it
only for its key and for pasting. Access you gave before updating to 27.3 stays in place.

See [Apple's guide](https://support.apple.com/en-us/149699) for more about this permission.

## Behaviour

Right ⌘ is the default key. Settings can change it to Right ⌥ or Fn, and turn hands-free off.

- **Hold**: records while Right ⌘ is down. Holds under 0.3 s are ignored. Pressing any other key or
  clicking cancels, so Right ⌘ + C still works.
- **Hands-free**: double-tap Right ⌘ to start, tap once to finish. Typing, clicking and shortcuts do not
  stop it. The text goes to wherever the cursor is when you finish.
- **Esc** discards the recording and any transcription in progress. The app in front also receives the Esc.
- Recording stops after 10 minutes and what you said is transcribed. The last 30 seconds count down.
- A pill at the bottom of the screen shows when Dictate is listening or transcribing, when the text is pasted,
  and any problem.
- The pill also shows your latest words as you speak, on one line that slides along. This is a preview: the
  pasted text comes from a final pass and can differ slightly. Turn it off with **Show Live Text** in the menu.
- With **Reduce Motion** on in System Settings, the pill only fades in and out.
- Text is pasted through the clipboard, which is then restored.
- In password fields the text is only copied, never typed.
- 25 European languages, detected automatically.

## Custom words

Add names that Dictate gets wrong in **Settings > Words**. With an empty list nothing extra is downloaded or run.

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

## Code

One Swift module, with a folder for each part. `Tests/DictateTests` has the same folders.

| Folder in `Sources/Dictate` | What it does |
|---|---|
| `App` | Starts the app. `AppDelegate` creates every part and connects them |
| `CommandLine` | The `--transcribe` and `--test-words` commands |
| `UI` | `MenuBar`, `Pill` and `Settings` |
| `Dictation` | From key press to pasted text, and the user's settings |
| `Hotkey` | What the dictate key's presses mean |
| `Audio` | Records the microphone |
| `Speech` | `Transcription`, `CustomWords`, and the `Models` they need |
| `System` | macOS permissions, sent key presses, and file changes |

Rules that keep the parts separate:

- `UI` uses the other parts, but only `App` uses `UI`. `DictationController` publishes its state and events; the menu and
  the pill observe them.
- `Hotkey`, `Audio`, `Speech` and `System` do not use `Dictation`.
- A part gets what it needs through its `init`. Only `AppDelegate` and the commands create the long-lived objects.

## Check the model without a microphone

```bash
.build/release/Dictate --transcribe recording.wav
```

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
