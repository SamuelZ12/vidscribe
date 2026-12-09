#!/usr/bin/env bash
# -c, and -l with a language Cohere Transcribe 2 lacks, run Qwen3-ASR; a Cohere language keeps the default.
set -euo pipefail
cli="$(cd "$(dirname "$0")/.." && pwd)/bin/vidscribe"
export PATH="$HOME/.local/bin:$PATH"
command -v mlx_audio.stt.generate >/dev/null || { echo "skip: mlx-audio not installed"; exit 0; }
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export VIDSCRIBE_OUTDIR="$tmp/text"; unset VIDSCRIBE_MODEL
say -o "$tmp/hi.aiff" "Hello there, this is a test." 2>/dev/null \
  || ffmpeg -nostdin -loglevel error -f lavfi -i sine=frequency=440:duration=2 "$tmp/hi.aiff"

check() {  # check <want: qwen|cohere> <args...>
  local want="$1"; shift
  "$cli" "$tmp/hi.aiff" -a "$@" > /dev/null 2> "$tmp/err" || { cat "$tmp/err" >&2; exit 1; }
  if grep -q "needs Qwen3-ASR" "$tmp/err"; then got=qwen; else got=cohere; fi
  [[ "$got" == "$want" ]] || { echo "vidscribe $*: ran $got, want $want" >&2; cat "$tmp/err" >&2; exit 1; }
  echo "ok: ${*:-no flags} -> $want"
}
check cohere
check cohere -l English
check cohere -l zh
check qwen -l th
check qwen -l Hindi
check qwen -c "Letta, Qwen"
check cohere -l AuTo
check qwen -m mlx-community/Cohere-Transcribe-2.0-8bit -c "Letta"
