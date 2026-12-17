#!/usr/bin/env bash
set -euo pipefail
cli="$(cd "$(dirname "$0")/.." && pwd)/bin/vidscribe"
export PATH="$HOME/.local/bin:$PATH"
if [[ $OSTYPE != linux* ]]; then
  command -v mlx_audio.stt.generate >/dev/null || { echo 'skip: mlx-audio not installed'; exit 0; }
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export VIDSCRIBE_OUTDIR="$tmp/text"
unset VIDSCRIBE_MODEL
if [[ $OSTYPE == linux* ]]; then
  ffmpeg -nostdin -loglevel error -f lavfi -i 'flite=text=Hello there this is a test of the microphone.' "$tmp/hi.aiff"
else
  say -o "$tmp/hi.aiff" 'Hello there, this is a test of the microphone.'
fi
ffmpeg -nostdin -loglevel error -f lavfi -i color=size=64x64 -i "$tmp/hi.aiff" -shortest "$tmp/talk.mp4"
"$cli" "$tmp/talk.mp4" >"$tmp/out" 2>"$tmp/err"
cmp "$tmp/out" "$tmp/text/talk.txt"
[[ -s $tmp/out && $(wc -l <"$tmp/err") -eq 2 ]]
mv "$tmp/text/talk.srt" "$tmp/expected.srt"
"$cli" "$tmp/talk.mp4" --timed >"$tmp/timed" 2>"$tmp/err"
cmp "$tmp/expected.srt" "$tmp/text/talk.srt"
grep -q '^cues: [1-9]' "$tmp/timed"
grep -q '^\[00:00:' "$tmp/timed"
mv "$tmp/text/talk.srt" "$tmp/timed.srt"
"$cli" "$tmp/talk.mp4" -a -f srt >"$tmp/out" 2>"$tmp/err"
[[ ! -s $tmp/out && $(cat "$tmp/err") == "transcript: $tmp/text/talk.srt" ]]
[[ -s $tmp/text/talk.srt ]]
for fmt in json vtt; do
  "$cli" "$tmp/talk.mp4" -f "$fmt" >"$tmp/out" 2>"$tmp/err"
  [[ ! -s $tmp/out && $(cat "$tmp/err") == "transcript: $tmp/text/talk.$fmt" ]]
  grep -iq microphone "$tmp/text/talk.$fmt"
done
ffmpeg -nostdin -loglevel error -stream_loop 40 -i "$tmp/hi.aiff" "$tmp/long.wav"
"$cli" "$tmp/long.wav" --preview >"$tmp/preview" 2>"$tmp/err"
PYTHONOPTIMIZE='' python3 - "$tmp/preview" "$tmp/text/long.txt" <<'PY'
from pathlib import Path
import sys
view, full = map(Path, sys.argv[1:])
text = full.read_text()
assert len(text) > 1200
assert view.read_text() == f'{text[:1200]}\ntruncated: 1200 of {len(text)} characters. Read {full} for the full transcript\n'
PY
