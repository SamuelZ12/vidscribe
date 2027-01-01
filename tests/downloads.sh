#!/usr/bin/env bash
# Real yt-dlp against a local server that loses fragments, answers 403 and serves lists.
set -euo pipefail
. "$(dirname "$0")/setup.sh"
[[ -n $yt_dlp ]] || { echo 'skip: yt-dlp not installed'; exit 0; }
export yt_dlp
cat > "$bin/yt-dlp" <<'STUB'
#!/usr/bin/env bash
args=()
for a in "$@"; do
  [[ -n ${NO_PAUSE:-} ]] && a=${a/fragment:exp=1:10/fragment:0}
  [[ -n ${INFO:-} && $a == http* ]] && args+=(--load-info-json "$INFO") || args+=("$a")
done
exec "$yt_dlp" "${args[@]}"
STUB
chmod +x "$bin/yt-dlp"

mkdir "$tmp/site"
cd "$tmp/site"
make() { ffmpeg -nostdin -loglevel error -y "$@"; }
make -f lavfi -i sine=duration=2 tone.wav
make -f lavfi -i sine=duration=5 song.m4a
make -f lavfi -i testsrc=duration=3:size=64x64:rate=10 -f lavfi -i sine=duration=3 video.mp4
make -f lavfi -i sine=duration=12 -c:a aac -f hls -hls_time 4 -hls_list_size 0 -hls_segment_filename 'part%d.ts' stream.m3u8
python3 "$tests/server.py" . "$tmp/port" 2>"$tmp/log" & server=$!
for _ in {1..50}; do [[ -s $tmp/port ]] && break; sleep 0.1; done
site="http://127.0.0.1:$(cat "$tmp/port")"

name='a short outage in the middle of a stream passes'
run 0 "$site/outage/stream.m3u8" -a
heard 12
echo "ok: $name"

name='a lost piece of a stream is left out with a warning'
NO_PAUSE=1 run 0 "$site/gone/stream.m3u8" -a
heard 12  # its time is kept as silence
says 'warning: the site did not serve every piece of the stream'
says 'later cue times may be early'
echo "ok: $name"

name='a stream that is mostly lost fails'
NO_PAUSE=1 run 1 "$site/most/stream.m3u8" -a
says 'error: the site did not serve most of the stream'
echo "ok: $name"

name='a piece that comes back late is fetched again'  # after the first fetch gave up on it
NO_PAUSE=1 run 0 "$site/late/stream.m3u8" -a
heard 12
[[ $(cat "$tmp/stderr") == transcript:* ]] || no 'warned about a piece it got'
echo "ok: $name"

name='one 403 is retried, a lasting one is not hidden'
run 0 "$site/once/tone.wav" -a
run 1 "$site/denied/tone.wav" -a
says 'error: access denied'
echo "ok: $name"

name='-a on TikTok takes the sound of the video, not the song'
cat > "$tmp/tiktok.json" <<JSON
{"id": "1", "title": "t", "extractor": "TikTok", "extractor_key": "TikTok", "webpage_url": "$site/ok/1", "formats": [
 {"format_id": "audio", "url": "$site/ok/song.m4a", "ext": "m4a", "acodec": "aac", "vcodec": "none"},
 {"format_id": "h264", "url": "$site/ok/video.mp4", "ext": "mp4", "acodec": "aac", "vcodec": "h264"}]}
JSON
INFO="$tmp/tiktok.json" run 0 https://tiktok.invalid/1 -a
heard 3
echo "ok: $name"

name='a feed gives its first item and the count'
{
  echo '<rss version="2.0"><channel><title>Feed</title>'
  for i in 1 2 3; do
    cp tone.wav "episode$i.wav"
    echo "<item><title>$i</title><link>$site/ok/episode$i.wav</link><enclosure url=\"$site/ok/episode$i.wav\" type=\"audio/wav\"/></item>"
  done
  echo '</channel></rss>'
} > feed.xml
run 0 "$site/ok/feed.xml" -a
says 'warning: this link has 3 items. Only the first was transcribed'
grep -q 'episode1' "$tmp/log" || no 'episode 1 was not fetched'
grep -q 'episode[23]' "$tmp/log" && no 'later episodes were fetched'
run 0 "$site/ok/tone.wav" -a
[[ $(cat "$tmp/stderr") == transcript:* ]] || no 'warned about a single item'
echo "ok: $name"

name='a list of unknown length is pointed out'  # a YouTube channel gives no count
cat > "$bin/yt-dlp" <<'STUB'
#!/usr/bin/env bash
while [[ $1 != -o ]]; do shift; done
cp "$tmp/site/tone.wav" "$(dirname "$2")/first.wav"
printf '%s\nNA 1\n' "$(dirname "$2")/first.wav"
STUB
run 0 https://example.invalid/channel -a
says 'warning: this link is a list. Only its first item was transcribed'
echo "ok: $name"

name='the videos folder is checked before the download'
printf '#!/bin/sh\ntouch "$tmp/downloaded"\nexit 1\n' > "$bin/yt-dlp"
printf '#!/bin/sh\ncase "$*" in *videos*) exit 1;; esac\nexec /bin/mkdir "$@"\n' > "$bin/mkdir"
chmod +x "$bin/mkdir"
run 1 https://example.invalid/talk
says 'error: cannot write /tmp/vidscribe/videos'
[[ ! -e $tmp/downloaded ]] || no 'downloaded first'
echo "ok: $name"
