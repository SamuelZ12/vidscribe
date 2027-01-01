#!/usr/bin/env bash
# Whisper stops at 224 tokens a window, skips speech after a pause and invents some where nobody speaks. No speech may go missing
# without a warning. Runs both backends on a stand-in for Whisper, so it needs only numpy.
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
with wave.open('late.wav', 'wb') as w:
    w.setparams((1, 2, 16000, 0, 'NONE', None))
    w.writeframes(np.repeat([0, 0, 0, 400, 500], 16000).astype('<i2').tobytes())
with wave.open('noise.wav', 'wb') as w:  # its samples cancel out, so the stand-in voice detector hears nothing
    w.setparams((1, 2, 16000, 0, 'NONE', None))
    w.writeframes(np.tile(np.array([3000, -3000], '<i2'), 8000 * 20).tobytes())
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
name='Linux: speech after a pause is written'  # as on the Mac below: pieces of 30 s would lose it
TOKENS=5 linux dense.wav | words | diff - <(all 70) || no 'words differ'
echo "ok: $name"
name='Linux: a piece Whisper was unsure of is redone'
UNSURE=30 linux dense.wav | words | diff - <(all 70) || no 'words differ'
echo "ok: $name"
name='Linux: short answers by a quiet speaker are written'  # the first ones are 20 times quieter than the last
TOKENS=0 linux dense.wav | words | diff - <(all 70) || no 'words differ'
echo "ok: $name"
name='Linux: noise is not transcribed'  # Whisper writes a credit line or "Thank you." on it
linux noise.wav > noise.txt || no 'transcribed noise'
[[ ! -s noise.txt || $(cat noise.txt) == '' ]] || no 'transcribed noise'
echo "ok: $name"
name='Linux: a cue starts at the voice, not at the pause before it'
"$python" - <<'PY' || no 'the cue starts too early'
import sys, wave
from vidscribe_linux import whisper
with wave.open('late.wav') as audio:
    cues = whisper(audio, 'turbo', 'hi', None, sys.stderr)
assert cues[0]['start'] == 2, cues  # 1 s before the voice
PY
echo "ok: $name"
name='Linux: a long file is given in batches'  # 11 minutes; faster-whisper holds the features of all pieces it is given
"$python" - <<'PY' || no 'too many pieces at once'
import sys, wave
import numpy as np
import faster_whisper
from vidscribe_linux import whisper
with wave.open('long.wav', 'wb') as w:
    w.setparams((1, 2, 16000, 0, 'NONE', None))
    w.writeframes(np.full(16000 * 660, 3000, '<i2').tobytes())
with wave.open('long.wav') as audio:
    cues = whisper(audio, 'turbo', 'hi', None, sys.stderr)
assert len(cues) >= 66 and max(faster_whisper.given) <= 64, (len(cues), faster_whisper.given)
PY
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
words < "$tmp/stdout" | diff - <(all 8) || no 'words differ'
echo "ok: $name"
name='Mac: noise is not transcribed'
mac noise.wav
[[ ! -s $tmp/stdout ]] || no 'transcribed noise'
says 'speech: none detected'
echo "ok: $name"
name='Mac: without the voice detector everything is transcribed'  # its download can fail
OFFLINE=1 mac dense.wav
words < "$tmp/stdout" | diff - <(all 70) || no 'words differ'
says 'warning: no voice detector'
echo "ok: $name"
name='Mac: cues of redone windows keep their times'
mac dense.wav -f json
"$python" - "$tmp/out/dense.json" <<'PY' || no 'times are off'
import json, sys
cues = json.load(open(sys.argv[1]))['segments']
assert len(cues) > 3 and all(int(c['text'].split()[0][1:]) == int(c['start']) + 1 for c in cues), cues
assert cues[-1]['end'] == 70, cues
assert all(a['end'] <= b['start'] for a, b in zip(cues, cues[1:])), cues
PY
echo "ok: $name"
name='Mac: a cue starts at the voice, not at the pause before it'
mac late.wav -f json
"$python" -c 'import json; cues = json.load(open("out/late.json"))["segments"]; assert cues[0]["start"] == 2, cues' || no 'the cue starts too early'
echo "ok: $name"
name='Mac: a stretch that stays cut off is named'
HOPELESS=5 mac hopeless.wav
words < "$tmp/stdout" | grep -qx s20 || no 'the end is missing'
says 'warning: transcript cut off in 00:00:0'
echo "ok: $name"
