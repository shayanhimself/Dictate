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
| Custom words (optional, for names it mishears) | [Parakeet CTC 110M](https://huggingface.co/FluidInference/parakeet-ctc-110m-coreml) | FluidAudio (Core ML) | 0.11 billion | ~100 MB | CC-BY-4.0 | Planned; used only if you add words |
| Cleanup (fillers, repeats, self-corrections) | [Qwen3.5 2B](https://huggingface.co/Qwen/Qwen3.5-2B) or [4B](https://huggingface.co/Qwen/Qwen3.5-4B), 4-bit | [llama.cpp](https://github.com/ggml-org/llama.cpp), inside the app | 2 or 4 billion | ~1.3 or ~2.7 GB | Apache-2.0 | Maybe later |

## Build

```bash
./scripts/build-app.sh                 # downloads the model on first launch (about 615 MB)
./scripts/build-app.sh --bundle-model  # model inside the app; works with no internet
```

The app is written to `dist/Dictate.app`. `--bundle-model` needs the model to be downloaded already.

Set `SIGN_IDENTITY` to sign with a certificate. Without it the app is signed ad-hoc, and macOS
asks for Accessibility access again after each rebuild: remove the old Dictate entry in
System Settings > Privacy & Security > Accessibility, then add the new one.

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
To update later: quit Dictate, run `git pull`, then build and open it again.

## Permissions

- **Microphone**: to hear you. Audio stays in memory and is never saved.
- **Accessibility**: to notice Right ⌘ in other apps and to paste the text.

## Behaviour

- **Hold**: records while Right ⌘ is down. Holds under 0.3 s are ignored. Pressing any other key or
  clicking cancels, so Right ⌘ + C still works.
- **Hands-free**: double-tap Right ⌘ to start, tap once to finish. Typing, clicking and shortcuts do not
  stop it. The text goes to wherever the cursor is when you finish.
- **Esc** discards the recording and any transcription in progress. The app in front also receives the Esc.
- Recording stops after 10 minutes and what you said is transcribed. The last 30 seconds count down.
- A pill at the bottom of the screen shows when Dictate is listening or transcribing, and any problem.
- The pill also shows your latest words as you speak, in at most two lines. This is a preview: the pasted
  text comes from a final pass and can differ slightly. Turn it off with **Show Live Text** in the menu.
- Text is pasted through the clipboard, which is then restored.
- In password fields the text is only copied, never typed.
- 25 European languages, detected automatically.

## Check the model without a microphone

```bash
.build/release/Dictate --transcribe recording.wav
```

## Tests

```bash
swift test
```
