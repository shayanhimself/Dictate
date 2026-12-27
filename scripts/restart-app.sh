#!/bin/bash
# Quits Dictate, rebuilds ~/Applications/Dictate.app and opens it.
# Takes the same options as build-app.sh, such as --bundle-model.
set -euo pipefail
cd "$(dirname "$0")/.."

# Compile first, so a build error leaves the running app alone.
swift build -c release

if pkill -x Dictate; then
    # Wait until it is gone, otherwise `open` can bring back the old one.
    for _ in {1..50}; do
        pgrep -x Dictate >/dev/null || break
        sleep 0.1
    done
    pkill -9 -x Dictate || true
fi

./scripts/build-app.sh "$@"
open "$HOME/Applications/Dictate.app"
