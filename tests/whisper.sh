#!/usr/bin/env bash
# Whisper stops at 224 tokens a window and skips speech after a pause or by a quiet speaker. No speech may go missing without a warning. Runs both backends on a
# stand-in for Whisper, so it needs only numpy.
set -euo pipefail
. "$(dirname "$0")/setup.sh"
for python in "$venv/python" "$(sed -n '1s/^#!//p' "$(PATH="${venv%/share*}/bin:$PATH" command -v mlx_audio.stt.generate || echo /dev/null)")" "$(command -v python3)"; do
  [[ -x $python ]] && "$python" -c 'import numpy' 2>/dev/null && break
  python=
done
[[ -n $python ]] || { echo 'skip: numpy not installed'; exit 0; }
printf '#!%s\n' "$python" > "$bin/mlx_audio.stt.generate"
export PYTHONPATH="$tests/stubs:$tests/../lib" PYTHONDONTWRITEBYTECODE=1 PYTHONOPTIMIZE=
cd "$tmp"

"$python" - <<'PY'
import wave
import numpy as np
for name, seconds in (('dense', 70), ('hopeless', 20), ('short', 8), ('padded', 8)):
    with wave.open(name + '.wav', 'wb') as w:
        w.setparams((1, 2, 16000, 0, 'NONE', None))
        w.writeframes(np.repeat(np.arange(1, seconds + 1) * 100, 16000).astype('<i2').tobytes())
        if name == 'padded':
            w.writeframes(bytes(2 * 16000 * 30))
PY
all() { seq -f 's%g' "$1"; }
words() { tr -s ' \n' '\n' | grep . | uniq; }  # a word cut in two is written twice

linux() {  # linux <file>: the words lib/vidscribe_linux.py writes
  "$python" - "$1" 2>"$tmp/stderr" <<'PY'
import sys
import wave
from vidscribe_linux import whisper
with wave.open(sys.argv[1]) as audio:
    cues = whisper(audio, 'turbo', 'hi', None, sys.stderr)
assert all(int(c['text'].split()[0][1:]) == int(c['start']) + 1 for c in cues), cues  # second N starts at N - 1
print(*(c['text'] for c in cues))
PY
}
for file in dense:70 short:8; do
  name="Linux: every second of ${file%:*} speech is written"
  linux "${file%:*}.wav" | words | diff - <(all "${file#*:}") || no 'words differ'
  [[ ! -s $tmp/stderr ]] || no 'warned'
  echo "ok: $name"
done
name='Linux: a stretch that stays cut off is named'
HOPELESS=5 linux hopeless.wav | words | grep -qx s20 || no 'the end is missing'
says 'warning: transcript cut off in 00:00:0'
echo "ok: $name"
name='Linux: a quiet speaker is written'
TOKENS=5 linux dense.wav | words | diff - <(all 70) || no 'words differ'
echo "ok: $name"
name='Linux: a piece Whisper was unsure of is redone'
UNSURE=30 linux dense.wav | words | diff - <(all 70) || no 'words differ'
echo "ok: $name"
name='Linux: noise is not transcribed'  # Whisper writes "Thank you." on it, and the voice detector hears nothing
[[ -z $(TOKENS=0 linux short.wav) ]] || no 'transcribed noise'
echo "ok: $name"

mac() { run 0 "$1" -l hi -m mlx-community/whisper-large-v3-turbo-asr-fp16 "${@:2}"; }
for file in dense:70 short:8; do
  name="Mac: every second of ${file%:*} speech is written"
  mac "${file%:*}.wav"
  words < "$tmp/stdout" | diff - <(all "${file#*:}") || no 'words differ'
  grep -q 'cut off' "$tmp/stderr" && no 'warned'
  echo "ok: $name"
done
name='Mac: speech after a pause is written'  # too few tokens to reach the limit, but Whisper stops early in a long window
TOKENS=5 mac dense.wav
words < "$tmp/stdout" | diff - <(all 70) || no 'words differ'
echo "ok: $name"
name='Mac: a piece Whisper was unsure of is redone'
UNSURE=30 mac dense.wav
words < "$tmp/stdout" | diff - <(all 70) || no 'words differ'
echo "ok: $name"
name='Mac: silence is not transcribed'  # Whisper writes "Thank you." on it
mac padded.wav
words < "$tmp/stdout" | grep -v s0 | diff - <(all 8) || no 'words differ'
[[ $(grep -o s0 "$tmp/stdout" | wc -l) -le 1 ]] || no 'transcribed the silence'
echo "ok: $name"
name='Mac: cues of redone windows keep their times'
mac dense.wav -f json
"$python" - "$tmp/out/dense.json" <<'PY' || no 'times are off'
import json, sys
cues = json.load(open(sys.argv[1]))['segments']
assert len(cues) > 3 and all(int(c['text'].split()[0][1:]) == int(c['start']) + 1 for c in cues), cues
assert cues[-1]['end'] == 70, cues
PY
echo "ok: $name"
name='Mac: a stretch that stays cut off is named'
HOPELESS=5 mac hopeless.wav
words < "$tmp/stdout" | grep -qx s20 || no 'the end is missing'
says 'warning: transcript cut off in 00:00:0'
echo "ok: $name"
