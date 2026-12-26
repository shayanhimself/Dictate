#!/bin/bash
# Builds dist/Dictate.app.
#   --bundle-model   put the speech model inside the app, so it never needs the internet
#   SIGN_IDENTITY    code-signing identity to use (default: ad-hoc)
set -euo pipefail
cd "$(dirname "$0")/.."

model="$HOME/Library/Application Support/FluidAudio/Models/parakeet-ultra"
app=dist/Dictate.app

swift build -c release
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/Dictate "$app/Contents/MacOS/"
cp Support/Info.plist "$app/Contents/"
cp Support/NOTICE.txt "$app/Contents/Resources/"

if [[ "${1:-}" == "--bundle-model" ]]; then
    if [[ ! -d "$model" ]]; then
        echo "Speech model not found at: $model" >&2
        echo "Run Dictate once so it downloads the model, then try again." >&2
        exit 1
    fi
    cp -R "$model" "$app/Contents/Resources/SpeechModel"
fi

codesign --force --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
du -sh "$app"
