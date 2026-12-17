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
