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
says 'audio timestamps jump'
echo "ok: $name"

name='a file with both a gap and an overlap keeps all speech'
make -i whole.webm -c copy -bsf:a 'setts=ts=PTS+if(gte(PTS*TB\,2)\,1/TB)-if(gte(PTS*TB\,4)\,1/TB)' both.webm
run 0 both.webm
heard 6
says 'audio timestamps jump'
echo "ok: $name"

name='a broken timestamp does not become hours of silence'
make -i whole.webm -c copy -bsf:a 'setts=ts=PTS+if(gte(PTS*TB\,3)\,7200/TB)' broken.webm
run 0 broken.webm
heard 6
says 'audio timestamps jump'
echo "ok: $name"

name='a long gap that does not fit on the disk is left out'  # half an hour of silence is 58 MB
make -i whole.webm -c copy -bsf:a 'setts=ts=PTS+if(gte(PTS*TB\,3)\,1800/TB)' gap.webm
(trap '' XFSZ; ulimit -f 20000; run 0 gap.webm)
heard 6
says 'audio timestamps jump'
echo "ok: $name"

name='a change from 5.1 to stereo adds no time'  # as when a broadcast goes to an ad
make -f lavfi -i sine=duration=3 -c:a aac -ac 6 show.ts
make -f lavfi -i sine=duration=3 -c:a aac -ac 2 ad.ts
cat show.ts ad.ts > tv.ts
run 0 tv.ts
heard 6
[[ $(cat stderr) == transcript:* ]] || no 'warned'
echo "ok: $name"

name='any TMPDIR works'
for dir in 'a:b' 'a\b' "it's" '50%'; do
  mkdir "$dir"
  TMPDIR="$tmp/$dir" run 0 tv.ts
  heard 6
done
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
