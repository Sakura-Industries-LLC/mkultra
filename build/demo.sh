#!/bin/sh
# Copyright (c) 2026 Sakura Industries LLC.
#
# SPDX-License-Identifier: AGPL-3.0-only

# Record the terminal demo of the README and the documentation site.
# Usage: sh build/demo.sh <output directory>, from the checkout's root; `mku run demo` runs it.
# Writes <output directory>/mkultra-demo.cast with asciinema and mkultra-demo.svg from it with svg-term.
# `sh build/demo.sh --session` is the recorded session itself: it types and runs the MKUltra commands and shows both reports.
set -eu

COLS=100
ROWS=28

# Print a prompt, type the command `$1` one character at a time, then run it.
# The typed text shows the temporary directory `$DEMO_WORK` by the short name that the recording gives it.
type_and_run() {
    printf '\033[1;32m$\033[0m '
    sleep 0.3
    rest=$(printf '%s\n' "$1" | sed 's|\$DEMO_WORK|/tmp/mkultra-demo|g')
    while [ -n "$rest" ]; do
        next=${rest#?}
        printf '%s' "${rest%"$next"}"
        rest=$next
        sleep 0.04
    done
    sleep 0.3
    printf '\n'
    sh -c "$1" || : >"$DEMO_WORK/failed"
    sleep 0.3
}

if [ "${1:-}" = --session ]; then
    type_and_run "mku --banner build ci"
    type_and_run "mku --no-banner build ci"
    type_and_run "mku --no-banner why clippy"
    type_and_run "mku --no-banner execute --output=\$DEMO_WORK/report.txt -- sh -c 'wc -l README.md'"
    type_and_run "cat \$DEMO_WORK/report.txt"
    type_and_run "mku --no-banner execute --json --output=\$DEMO_WORK/report.json -- sh -c 'wc -l README.md'"
    type_and_run "cat \$DEMO_WORK/report.json"
    printf '\033[1;32m$\033[0m '
    sleep 1
    exit 0
fi

output=${1:?usage: sh build/demo.sh <output directory>}
for tool in asciinema svg-term; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "demo: $tool is not on PATH; install it to record the demo" >&2
        exit 1
    fi
done

# Record the MKUltra that runs this script, when MKUltra runs it, so the session shows the same build of MKUltra.
mku=$(readlink -f "/proc/$PPID/exe" 2>/dev/null || true)
if [ "${mku##*/}" = mku ]; then
    PATH=${mku%/*}:$PATH
elif ! command -v mku >/dev/null 2>&1; then
    echo "demo: mku is not on PATH" >&2
    exit 1
fi

checkout=$(pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/mkultra-demo.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/cache"

# A fresh MKUltra cache makes the first build run everything; Cargo keeps its warm target directory and home.
MKULTRA_CACHE_DIR=$work/cache TERM=xterm-256color PATH=$PATH DEMO_WORK=$work \
    asciinema rec --quiet --overwrite --cols "$COLS" --rows "$ROWS" --idle-time-limit 0.3 \
    --title MKUltra --command "sh build/demo.sh --session" "$work/raw.cast"
if [ -e "$work/failed" ]; then
    echo "demo: a recorded command failed; see the recording in $work/raw.cast" >&2
    trap - EXIT
    exit 1
fi

# Cap every gap between two events at 0.3 seconds in the file itself, so every player shows the same timing.
awk 'NR == 1 { print; next }
{
    comma = index($0, ",")
    time = int(substr($0, 2, comma - 2) * 1000000 + 0.5)
    gap = time - last
    if (gap > 300000) gap = 300000
    now += gap
    last = time
    printf "[%d.%06d%s\n", int(now / 1000000), now % 1000000, substr($0, comma)
}' "$work/raw.cast" >"$work/capped.cast"

# Give machine-specific paths fixed, short names: the checkout, the temporary cache, then the home directory.
replace() {
    if [ -n "$1" ] && [ "$1" != / ]; then
        escaped=$(printf '%s\n' "$1" | sed 's/[][\\.*^$|]/\\&/g')
        sed "s|$escaped|$2|g" "$work/short.cast" >"$work/next.cast"
        mv "$work/next.cast" "$work/short.cast"
    fi
}
cp "$work/capped.cast" "$work/short.cast"
replace "$checkout" "~/mkultra"
replace "$work" "/tmp/mkultra-demo"
replace "$(realpath -m "$work")" "/tmp/mkultra-demo"
replace "${HOME:-}" "~"
# Check the text of the whole recording, since one path can span several events.
python3 -I -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as cast:
    text = cast.readline() + "".join(json.loads(line)[2] for line in cast)
left = [path for path in sys.argv[2:] if path not in ("", "/") and path in text]
for path in left:
    print("demo: the recording still holds the path " + path, file=sys.stderr)
sys.exit(1 if left else 0)
' "$work/short.cast" "$checkout" "$work" "$(realpath -m "$work")" "${HOME:-}"

mkdir -p "$output"
cp "$work/short.cast" "$output/mkultra-demo.cast"
svg-term --in "$output/mkultra-demo.cast" --out "$output/mkultra-demo.svg" --width "$COLS" --height "$ROWS" --window
