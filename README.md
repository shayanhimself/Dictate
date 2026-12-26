# Dictate

Hold **Right ⌘** in any Mac app, speak, let go: the text appears at your cursor.
Speech recognition (Parakeet Ultra) runs inside the app. No account, no server.

Needs Apple Silicon and macOS 14 or later.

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

- Holds under 0.3 s are ignored. Recording stops after 2 minutes.
- Pressing any other key (Esc included) or clicking while holding cancels, so Right ⌘ + C still works.
- Text is pasted through the clipboard, which is then restored.
- In password fields the text is only copied, never typed.
- 25 European languages, detected automatically.

## Check the model without a microphone

```bash
.build/release/Dictate --transcribe recording.wav
```
