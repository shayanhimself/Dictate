# Dictate

Double-tap **Left ⌘** in any Mac app, speak, then tap it once to finish. Then press ⌘V, or let Dictate
[paste for you](docs/automatic-paste.md).

You can also hold the second tap while you speak, and let go to finish.

Speech recognition runs inside the app. No account, no server. Data stays local.

Needs Apple Silicon and macOS 14 or later.

<img src="docs/screenshots/pill.png" width="480" alt="The pill while listening, with live text, while transcribing, and after copying">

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
- **Accessibility** (optional): to paste the text for you. See [Automatic paste](docs/automatic-paste.md),
  and [Signing](docs/signing.md).

## Custom words

Add names that Dictate gets wrong in **Settings > Words**, or edit the list as a file.
See [Custom words](docs/custom-words.md).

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
