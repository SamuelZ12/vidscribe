#!/usr/bin/env bash
# -c and languages outside Cohere use the platform fallback.
set -euo pipefail
cli="$(cd "$(dirname "$0")/.." && pwd)/bin/vidscribe"
export PATH="$HOME/.local/bin:$PATH"
if [[ $OSTYPE == linux* ]]; then
  fallback=Whisper
  explicit=whisperian/cohere-transcribe-2.0-nano-onnx
else
  command -v mlx_audio.stt.generate >/dev/null || { echo "skip: mlx-audio not installed"; exit 0; }
  fallback=Qwen3-ASR
  explicit=mlx-community/Cohere-Transcribe-2.0-8bit
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export VIDSCRIBE_OUTDIR="$tmp/text"; unset VIDSCRIBE_MODEL
say -o "$tmp/hi.aiff" "Hello there, this is a test." 2>/dev/null \
  || ffmpeg -nostdin -loglevel error -f lavfi -i sine=frequency=440:duration=2 "$tmp/hi.aiff"

check() {  # check <want: fallback|cohere> <args...>
  local want="$1"; shift
  "$cli" "$tmp/hi.aiff" -a "$@" > /dev/null 2> "$tmp/err" || { cat "$tmp/err" >&2; exit 1; }
  if grep -q "needs $fallback" "$tmp/err"; then got=fallback; else got=cohere; fi
  [[ "$got" == "$want" ]] || { echo "vidscribe $*: ran $got, want $want" >&2; cat "$tmp/err" >&2; exit 1; }
  echo "ok: ${*:-no flags} -> $want"
}
check cohere
check cohere -l English
check cohere -l zh
check fallback -l th
check fallback -l Hindi
check fallback -c "Letta, Qwen"
check cohere -l AuTo
check fallback -m "$explicit" -c "Letta"

if [[ $OSTYPE != linux* ]]; then
  # Told the language, Qwen3-ASR writes the hotwords down for a piece of noise.
  ffmpeg -nostdin -loglevel error -f lavfi -i anoisesrc=color=pink:seed=1:amplitude=0.03:duration=60:sample_rate=16000 "$tmp/noise.wav"
  ffmpeg -nostdin -loglevel error -i "$tmp/hi.aiff" -i "$tmp/noise.wav" -i "$tmp/hi.aiff" -filter_complex "concat=n=3:v=0:a=1" -ar 16000 "$tmp/mix.wav"
  for file in noise mix; do
    "$cli" "$tmp/$file.wav" -a -l en -c "Parakeet, Letta, Qwen, Supabase, Vercel" > /dev/null 2>&1
    [[ -f "$tmp/text/$file.txt" ]] && ! grep -qi supabase "$tmp/text/$file.txt" || { echo "hotwords written over noise in $file" >&2; exit 1; }
  done
  [[ $(grep -oi "this is a test" "$tmp/text/mix.txt" | wc -l) -eq 2 ]] || { echo "speech beside noise lost" >&2; exit 1; }
  echo "ok: hotwords stay out of noise"
fi
