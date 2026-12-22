#!/bin/sh
# Set GODOT to override the executable. Run after importing the project.
set -eu
cd "$(dirname "$0")/.."

if [ -z "${GODOT:-}" ]; then
    for candidate in godot godot4 /Applications/Godot.app/Contents/MacOS/Godot \
            "$HOME/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot"; do
        if command -v "$candidate" >/dev/null 2>&1; then
            GODOT=$candidate
            break
        fi
    done
fi

# Godot can exit successfully if the runner itself fails to parse.
status=0
output=$("${GODOT:?Set GODOT to the Godot executable}" --headless --fixed-fps 60 \
    -s tests/test_match.gd "$@" 2>&1) || status=$?
printf '%s\n' "$output"
[ "$status" -eq 0 ] || exit "$status"
if ! printf '%s\n' "$output" | grep -Eq '^[1-9][0-9]* checks, 0 failures'; then
    echo "Missing successful test summary" >&2
    exit 1
fi
