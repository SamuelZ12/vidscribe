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
run 0
grep -Fxq "output: $VIDSCRIBE_OUTDIR" "$tmp/out"
run 0 --help
grep -q -- '--timed' "$tmp/out"
for flag in -o -m -f -l -c; do
  run 2 missing "$flag"
  grep -Fq -- "$flag needs a value" "$tmp/err"
done
run 2 --typo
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
echo 'ERROR: private video: secret' >&2
exit 1
SH
chmod +x "$HOME/.local/bin/yt-dlp"
run 1 https://example.invalid/secret
[[ ! -s $tmp/out && $(cat "$tmp/err") == 'error: access denied.'* ]]
grep -q secret "$tmp/err" && exit 1

ffmpeg -nostdin -loglevel error -f lavfi -i testsrc=duration=1:size=64x64:rate=5 -an "$tmp/silent.mp4"
run 0 --timed "$tmp/silent.mp4"
grep -Fxq 'cues: 0' "$tmp/out"
grep -Fxq 'duration: 1.00s' "$tmp/out"
grep -q 'no audio track' "$tmp/err"
run 1 "$tmp/silent.mp4" -a
grep -q '^error: no audio track' "$tmp/err"
