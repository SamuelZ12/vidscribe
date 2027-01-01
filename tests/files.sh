#!/usr/bin/env bash
# What the transcript files are called, and whose words a run prints.
set -euo pipefail
. "$(dirname "$0")/setup.sh"
cd "$tmp"
ffmpeg -nostdin -loglevel error -f lavfi -i sine=duration=1 plain.wav

name='names without an extension'
mkdir my.project
cp plain.wav my.project/recording
cp plain.wav recording2
run 0 my.project/recording
says "transcript: $tmp/out/recording.txt"
run 0 ./recording2
says "transcript: $tmp/out/recording2.txt"
echo "ok: $name"

name='a run prints its own words when another file of that name finishes first'
cat > "$bin/cat" <<'STUB'
#!/bin/sh
for f in "$tmp"/out/plain.*; do echo 'words of another file' > "$f"; done
exec /bin/cat "$@"
STUB
chmod +x "$bin/cat"
SAY='my words' run 0 plain.wav
[[ $(/bin/cat stdout) == 'my words' ]] || no "printed: $(/bin/cat stdout)"
echo "ok: $name"
