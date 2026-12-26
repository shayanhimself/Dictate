#!/bin/bash
# Measures custom words on the sentences in Tests/CustomWords.
#   (no option)      use your own recordings in Tests/CustomWords/recordings: 01.m4a, 02.m4a, ...
#   --say [voice]    use a computer voice instead, for a quick check
set -euo pipefail
cd "$(dirname "$0")/.."

folder=Tests/CustomWords
recordings=$folder/recordings

if [[ "${1:-}" == "--say" ]]; then
    recordings=$(mktemp -d)
    trap 'rm -rf "$recordings"' EXIT
    # A few at a time, while the app builds.
    export recordings voice="${2:-}"
    grep -v '^#' "$folder/sentences.tsv" | tr '\t\n' '\0\0' | xargs -0 -n 2 -P 4 bash -c \
        'say ${voice:+-v "$voice"} -o "$recordings/$0.aiff" "$1"' &
    speech=$!
elif [[ ! -d "$recordings" ]]; then
    echo "Record the sentences in $folder/sentences.tsv, for example with Voice Memos, and save" >&2
    echo "them in $recordings as 01.m4a, 02.m4a and so on. Or run: $0 --say" >&2
    exit 1
fi

swift build -c release
if [[ -n "${speech:-}" ]]; then wait "$speech"; fi
.build/release/Dictate --test-words "$folder/words.json" "$folder/sentences.tsv" "$recordings"
