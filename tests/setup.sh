# Sourced by tests that run the CLI on a stub speech model: it writes $SAY and keeps the audio it was given in $tmp/heard.wav.
cli="$(cd "$(dirname "$0")/.." && pwd)/bin/vidscribe"
tests="$(cd "$(dirname "$0")" && pwd)"
venv="$HOME/.local/share/vidscribe/bin"
yt_dlp=$(PATH="$venv:$PATH" command -v yt-dlp || true)
tmp=$(mktemp -d)
server=
trap 'rm -rf "$tmp"; [[ -z $server ]] || kill "$server"' EXIT
export HOME="$tmp/home" tmp
unset VIDSCRIBE_MODEL VIDSCRIBE_OUTDIR
bin="$HOME/.local/bin"
mkdir -p "$bin"
printf '#!%s\n' "$tmp/model" > "$bin/mlx_audio.stt.generate"
cat > "$tmp/model" <<'STUB'
#!/usr/bin/env bash
[[ $2 == --model ]] || exec python3 "$@"
python3 - "$@" <<'PY'
import os, shutil, sys
args = dict(zip(sys.argv[2::2], sys.argv[3::2]))
shutil.copy(args['--audio'], os.environ['tmp'] + '/heard.wav')
text = os.environ.get('SAY', 'hello')
with open(args['--output-path'] + '.' + args['--format'], 'w') as out:
    out.write(text if args['--format'] == 'txt' else f'1\n00:00:00,000 --> 00:00:01,000\n{text}\n\n')
PY
STUB
chmod +x "$tmp/model" "$bin/mlx_audio.stt.generate"

run() {  # run <exit status> <args...>
  local want=$1 status=0; shift
  rm -f "$tmp/heard.wav"
  "$cli" "$@" -o "$tmp/out" >"$tmp/stdout" 2>"$tmp/stderr" || status=$?
  [[ $status == "$want" ]] || no "exit $status, want $want"
}
no() { echo "FAIL $name: $1" >&2; cat "$tmp/stderr" >&2; exit 1; }
says() { grep -Fq -- "$1" "$tmp/stderr" || no "stderr lacks: $1"; }
heard() {  # seconds of audio the model was given, to 0.2 s
  local got; got=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$tmp/heard.wav")
  awk -v g="$got" -v w="$1" 'BEGIN { exit !(g > w - 0.2 && g < w + 0.2) }' || no "the model heard $got s, want $1"
}
