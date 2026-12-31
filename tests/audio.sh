#!/usr/bin/env bash
# What reaches the speech model from odd audio tracks.
set -euo pipefail
. "$(dirname "$0")/setup.sh"
make() { ffmpeg -nostdin -loglevel error -y "$@"; }
video=(-f lavfi -i testsrc=duration=6:size=64x64:rate=10)
cd "$tmp"

name='an ordinary mp3 is decoded as before'
make -f lavfi -i sine=duration=3 -c:a libmp3lame tone.mp3
make -i tone.mp3 -ac 1 -ar 16000 plain.wav
run 0 tone.mp3
cmp plain.wav heard.wav || no 'the audio changed'
echo "ok: $name"

name='a track that starts late keeps its place'
make "${video[@]}" -itsoffset 4 -f lavfi -i sine=duration=2 late.mp4
run 0 late.mp4
heard 6
echo "ok: $name"

name='a hole in the track keeps its length'
make -f lavfi -i sine=duration=6 -c:a libopus whole.webm
make -i whole.webm -c copy -bsf:a 'noise=drop=between(pts*tb\,2\,4)' hole.webm
run 0 hole.webm
heard 6
echo "ok: $name"

name='recordings joined end to end keep all speech'
cat whole.webm whole.webm > joined.webm
run 0 joined.webm
heard 12
says 'audio timestamps jump back'
echo "ok: $name"

name='two audio tracks are pointed out'
make -f lavfi -i sine=duration=2 -f lavfi -i sine=duration=2 -map 0 -map 1 -c:a aac two.m4a
run 0 two.m4a
says 'warning: 2 audio tracks'
run 0 tone.mp3
[[ $(cat stderr) == transcript:* ]] || no 'warned about one track'
echo "ok: $name"

name='an unreadable first track gives way to the readable one'  # an iPhone's spatial track beside its AAC one
make -f lavfi -i sine=duration=2 -f lavfi -i sine=duration=3 -map 0 -map 1 -c:a aac -ac:a:0 4 -ac:a:1 2 phone.mov
python3 - <<'PY'
data = open('phone.mov', 'rb').read()
first = data.index(b'stsd')
head, track = data[:first], data[first:]
track = track.replace(b'mp4a', b'apac', 1).replace(b'esds', b'none', 1)  # esds would still say AAC
open('phone.mov', 'wb').write(head + track)
PY
run 0 phone.mov
heard 3
echo "ok: $name"
