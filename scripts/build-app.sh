#!/bin/bash
# Builds ~/Applications/Dictate.app.
#   --bundle-model   put the speech models inside the app, so it never needs the internet
#   SIGN_IDENTITY    code-signing identity to use (default: the "Dictate" certificate if there is one,
#                    otherwise ad-hoc)
set -euo pipefail
cd "$(dirname "$0")/.."

models="$HOME/Library/Application Support/FluidAudio/Models"
model="$models/parakeet-ultra"
words_model="$models/parakeet-ctc-110m-coreml"
installed="$HOME/Applications/Dictate.app"
# Put together here first, so that a failed build leaves the installed app alone.
app=.build/Dictate.app

swift build -c release
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/Dictate "$app/Contents/MacOS/"
cp Support/Info.plist "$app/Contents/"
cp Support/NOTICE.txt Support/AppIcon.icns "$app/Contents/Resources/"

if [[ "${1:-}" == "--bundle-model" ]]; then
    if [[ ! -d "$model" ]]; then
        echo "Speech model not found at: $model" >&2
        echo "Run Dictate once so it downloads the model, then try again." >&2
        exit 1
    fi
    cp -R "$model" "$app/Contents/Resources/SpeechModel"
    if [[ -d "$words_model" ]]; then
        cp -R "$words_model" "$app/Contents/Resources/CustomWordsModel"
    else
        echo "Built without the custom words model, so custom words will need a download." >&2
        echo "To include it, download it in Dictate under Settings > Models, then build again." >&2
    fi
fi

identity="${SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
    # Not `find-identity -v`, which leaves out self-signed certificates.
    if security find-identity -p codesigning | grep '"Dictate"' >/dev/null; then
        identity=Dictate
    else
        identity=-
        echo "No \"Dictate\" certificate, so automatic paste needs its permission again. See docs/signing.md." >&2
    fi
fi
codesign --force --sign "$identity" "$app"
codesign --verify --strict "$app"

mkdir -p "$(dirname "$installed")"
rm -rf "$installed"
mv "$app" "$installed"
du -sh "$installed"
