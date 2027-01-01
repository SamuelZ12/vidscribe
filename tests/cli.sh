#!/usr/bin/env bash
set -euo pipefail
cli="$(cd "$(dirname "$0")/.." && pwd)/bin/vidscribe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" VIDSCRIBE_OUTDIR="$tmp/transcripts"
unset VIDSCRIBE_MODEL
mkdir -p "$HOME/.local/bin"
ln -s "$cli" "$HOME/.local/bin/vidscribe"

run() {
  local want=$1 status=0; shift
  "$cli" "$@" >"$tmp/out" 2>"$tmp/err" || status=$?
  if [[ $status != "$want" ]]; then cat "$tmp/err" >&2; exit 1; fi
}
version=$("$HOME/.local/bin/vidscribe" --version)
[[ -n $version && $("$cli" -v) == "$version" && $("$cli" -V) == "$version" ]]
if [[ -e $(dirname "$cli")/../.git ]]; then
  [[ $version == "$(unset GIT_DIR GIT_COMMON_DIR; git -C "$(dirname "$cli")/.." rev-parse --short HEAD)" ]]
  [[ $(GIT_DIR="$tmp/missing" GIT_COMMON_DIR="$tmp/missing" "$cli" -v) == "$version" ]]
fi
cp "$cli" "$tmp/standalone"
[[ $("$tmp/standalone" -V) == dev ]]
run 0
grep -Fxq "output: $VIDSCRIBE_OUTDIR" "$tmp/out"
run 0 --help
grep -q -- '--timed' "$tmp/out"
for flag in -o -m -f -l -c; do
  run 2 missing "$flag"
  grep -Fq -- "$flag needs a value" "$tmp/err"
done
run 2 --typo
[[ $(tail -1 "$tmp/err") == error:* ]]
grep -q 'unknown flag: --typo' "$tmp/err"
grep -q '^help: vidscribe .*--preview' "$tmp/err"
run 2 --at 5
grep -q 'removed' "$tmp/err"
run 2 missing -f csv
run 2 missing -f json --timed
run 2 missing extra
run 2 -a
run 1 missing
[[ ! -d $VIDSCRIBE_OUTDIR ]]

cat > "$HOME/.local/bin/yt-dlp" <<'SH'
#!/bin/sh
echo "${DOWNLOAD_ERROR:-ERROR: private video: secret}" >&2
exit 1
SH
chmod +x "$HOME/.local/bin/yt-dlp"
run 1 https://example.invalid/secret
[[ ! -s $tmp/out && $(cat "$tmp/err") == 'error: access denied.'* ]]
grep -q secret "$tmp/err" && exit 1
DOWNLOAD_ERROR='This video is private' run 1 https://example.invalid/secret
[[ $(cat "$tmp/err") == 'error: access denied.'* ]]
DOWNLOAD_ERROR='HTTP Error 404 for /private/403.mp4' run 1 https://example.invalid/403
[[ $(cat "$tmp/err") == 'error: download failed.'* ]]

ffmpeg -nostdin -loglevel error -f lavfi -i testsrc=duration=1:size=64x64:rate=5 -an "$tmp/silent.mp4"
run 0 --timed "$tmp/silent.mp4"
grep -Fxq 'cues: 0' "$tmp/out"
grep -Fxq 'duration: 1.00s' "$tmp/out"
grep -q 'no audio track' "$tmp/err"
run 1 "$tmp/silent.mp4" -a
grep -q '^error: no audio track' "$tmp/err"

ffmpeg -nostdin -loglevel error -f lavfi -i sine=duration=1 "$tmp/tone.wav"
printf '#!%s\n' "$tmp/model-python" > "$HOME/.local/bin/mlx_audio.stt.generate"
cat > "$tmp/model-python" <<'SH'
#!/usr/bin/env bash
if [[ $2 != --model ]]; then exec python3 "$@"; fi
echo 'model progress' >&2
echo "$*" > "$(dirname "$0")/args"
python3 - "$@" <<'PY'
from pathlib import Path
import os, sys
fmt = sys.argv[sys.argv.index('--format') + 1]
base = sys.argv[sys.argv.index('--output-path') + 1]
size = os.getenv('SIZE', '1201')
if size != 'missing':
    text = '話' * int(size)
    data = {'srt': f'1\n00:00:00,000 --> 00:00:01,000\n{text}\n\n',
            'txt': text, 'json': '{"text":"hello"}', 'vtt': 'WEBVTT\n\n00:00:00.000 --> 00:00:01.000\nhello\n'}
    Path(base + '.' + fmt).write_text(data[fmt])
PY
SH
chmod +x "$HOME/.local/bin/mlx_audio.stt.generate" "$tmp/model-python"
for fmt in json vtt srt; do
  run 0 "$tmp/tone.wav" -a -f "$fmt"
  [[ ! -s $tmp/out && $(cat "$tmp/err") == "transcript: $VIDSCRIBE_OUTDIR/tone.$fmt" ]]
done
run 0 "$tmp/tone.wav" --timed --preview
grep -q '^\[00:00:00\] 話' "$tmp/out"
grep -q '^truncated: 1200 of 1213 characters' "$tmp/out"
SIZE=0 run 0 "$tmp/tone.wav" --timed
grep -q 'speech: none detected' "$tmp/err"
SIZE=0 run 0 "$tmp/tone.wav"
[[ ! -s $tmp/out ]]
grep -Fxq 'speech: none detected' "$tmp/err"
SIZE=1201 run 0 "$tmp/tone.wav"
cmp "$tmp/out" "$VIDSCRIBE_OUTDIR/tone.txt"
[[ $(cat "$tmp/err") == "transcript: $VIDSCRIBE_OUTDIR/tone.txt" ]]
SIZE=missing run 1 "$tmp/tone.wav"
[[ ! -s $tmp/out && $(cat "$tmp/err") == 'error: no transcript produced.'* ]]
SIZE=1200 run 0 "$tmp/tone.wav" --preview
cmp "$tmp/out" "$VIDSCRIBE_OUTDIR/tone.txt"
run 0 "$tmp/tone.wav" --preview
grep -q '^truncated: 1200 of 1201 characters' "$tmp/out"

# the Mac switches to the first model that knows the language, and stops before any work when none does
export VIDSCRIBE_OUTDIR="$tmp/languages" PYTHONPATH="$(dirname "$cli")/../tests/stubs" PYTHONDONTWRITEBYTECODE=1
whisper=mlx-community/whisper-large-v3-turbo-asr-fp16 qwen=mlx-community/Qwen3-ASR-1.7B-8bit
run 2 "$tmp/tone.wav" -l Klingon
[[ $(tail -1 "$tmp/err") == 'error: Whisper does not know -l Klingon.'* ]]
grep -q 'using' "$tmp/err" && exit 1
run 2 https://example.invalid/talk -l Klingon -m $whisper
grep -q 'Whisper does not know -l Klingon' "$tmp/err"
run 2 "$tmp/tone.wav" -l ta --timed -m $qwen
[[ $(tail -1 "$tmp/err") == "error: Qwen3-ASR does not know -l ta. Use Whisper: vidscribe $tmp/tone.wav -l ta --timed -m $qwen -m $whisper" ]]
[[ ! -d $VIDSCRIBE_OUTDIR ]]
for lang in uk Tamil he iw ukr uk-UA; do
  run 0 "$tmp/tone.wav" -l "$lang"
  [[ $(head -1 "$tmp/err") == "vidscribe: -l $lang needs Whisper; using $whisper (about 1.6 GB on first use)" ]]
  grep -q 'ignores -c' "$tmp/err" && exit 1
done
[[ $(cat "$tmp/args") == *"--model $whisper"*'--language uk'* ]]
run 0 "$tmp/tone.wav" -l uk -c Letta
grep -Fxq 'warning: Whisper on the Mac ignores -c' "$tmp/err"
grep -Fxq "vidscribe: -l uk needs Whisper; using $whisper (about 1.6 GB on first use)" "$tmp/err"
for lang in th Hindi zh-CN farsi rus; do
  run 0 "$tmp/tone.wav" -l "$lang" -c Letta
  grep -Fxq "vidscribe: -l $lang needs Qwen3-ASR; using $qwen (about 2.5 GB on first use)" "$tmp/err"
  grep -q 'ignores -c' "$tmp/err" && exit 1
done
[[ $(cat "$tmp/args") == *"--language ru "* ]]
for lang in Mandarin auto eng deu; do
  run 0 "$tmp/tone.wav" -l "$lang"
  grep -q 'needs' "$tmp/err" && exit 1
done
unset PYTHONPATH
export VIDSCRIBE_OUTDIR="$tmp/transcripts"

export REAL_FFMPEG
REAL_FFMPEG=$(command -v ffmpeg)
cat > "$HOME/.local/bin/ffmpeg" <<'SH'
#!/bin/sh
echo 'raw decode diagnostic' >&2
exec "$REAL_FFMPEG" "$@"
SH
chmod +x "$HOME/.local/bin/ffmpeg"
run 0 "$tmp/tone.wav" -a -f srt
[[ ! -s $tmp/out && $(wc -l <"$tmp/err") -eq 2 ]]
grep -q '^warning: audio decoding errors' "$tmp/err"
[[ $(tail -1 "$tmp/err") == "transcript: $VIDSCRIBE_OUTDIR/tone.srt" ]]
