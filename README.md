# vidscribe

Lets AI agents watch videos, locally on Apple Silicon Macs and Linux. Give it a file or any URL yt-dlp handles. It returns a transcript and, for video, the path of the video file, so the agent can look at the picture with `ffmpeg`. Videos without an audio track get an empty transcript and the path. Speech recognition runs on-device. No API keys or hosted models.

## Does it help?

The transcript does. On 12 long talks, an agent with only `ffmpeg` scored 54% on the 12 questions about what was said. With vidscribe's transcript it scored 100%.

vidscribe used to have its own picture commands: overview sheets, `--at` and `--scan`. They did not beat an agent that runs `ffmpeg` on the video file. On the public [Video-Index v1.1](https://github.com/Espere-1119-Song/Video-Index) benchmark, they scored 38.2% and plain `ffmpeg` scored 37.7%, and they cost 23% more per question. So they were removed in November 2026 ([ADR-0009](docs/decisions/0009-drop-picture-commands.md)). The `v1` tag keeps them.

Tables, method, and limits: [docs/benchmark.md](docs/benchmark.md). Every run used Codex with `gpt-6.2-sol`.

## Install

- **Linux** (x86_64 or arm64): Python 3.11+ with `venv` and FFmpeg. On Ubuntu 24.04, run `sudo apt install python3-venv ffmpeg` first. The installer downloads Cohere Transcribe 2 Nano and needs about 1 GB installed. No GPU required. With an NVIDIA GPU on x86_64, run `./install.sh --nvidia` for the full model (about 10 GB).
- **Apple Silicon Mac**: [Homebrew](https://brew.sh). MLX downloads Cohere Transcribe 2 (~2.5 GB) on first use.

```sh
git clone https://github.com/SamuelZ12/vidscribe.git
cd vidscribe && ./install.sh
```

Make sure `~/.local/bin` is on your `PATH`, then check with `vidscribe -h`. Update with `git pull`. Manual install and uninstall: [docs/usage.md](docs/usage.md#install).

## Usage

```sh
vidscribe talk.mp4                                     # full text on stdout
vidscribe talk.mp4 --timed                             # duration, cue count and timestamped text
vidscribe talk.mp4 --preview                           # first 1200 characters, full file on disk
vidscribe "https://www.youtube.com/watch?v=<id>"       # downloads the video too
vidscribe "https://www.youtube.com/watch?v=<id>" -a    # transcript only
vidscribe memo.m4a -f srt -o ~/transcripts             # srt, kept outside /tmp
```

On YouTube's first video:

```console
$ vidscribe "https://www.youtube.com/watch?v=jNQXAC9IVRw"
video: /tmp/vidscribe/videos/jNQXAC9IVRw.mp4
transcript: /tmp/vidscribe/transcripts/jNQXAC9IVRw.txt
All right, so here we are, one of the elephants. Cool thing about these guys is that they have really, really, really long trunks, and that's that's cool. And that's pretty much all there is to say.
```

Use `--timed` to cite speech or find a frame without opening the `.srt`. Combine it with `-a` to skip the video or `--preview` for a short sample. If the sample cuts off, the last line gives the total character count and the file to read. No second transcription is needed.

Plain `txt` prints in full. `-f srt`, `-f vtt` and `-f json` write files without printing their contents. Paths, warnings and errors go to stderr. Run `vidscribe` to check the installation, `vidscribe --help` for examples or `vidscribe --version` for the source revision.

A 64-minute lecture took about 35 s on an M5 Pro Mac mini and [131 s on Linux with four ARM CPUs](docs/measurements.md#linux-speech-models), download included. Outputs stay in `/tmp/vidscribe/` for 3 days.

The defaults detect 14 languages, including Mandarin. For another language or to bias names with `-c`, vidscribe switches to Whisper Turbo on Linux, and on Mac to Qwen3-ASR or, for languages it does not know, Whisper Turbo. With the [NVIDIA install](docs/usage.md#linux), the same lecture took [15 s on an H100](docs/measurements.md#nvidia-h100), from a local file. Full [usage](docs/usage.md).

## Agent skill

```sh
npx skills add SamuelZ12/vidscribe
```

Needs Node.js 22.20+. Claude Code and Codex can also install it as a plugin:

```sh
claude plugin marketplace add SamuelZ12/vidscribe && claude plugin install vidscribe@vidscribe
codex plugin marketplace add SamuelZ12/vidscribe && codex plugin add vidscribe@vidscribe
```

The plugin adds the skill only, so run `./install.sh` as well. Otherwise, copy `skill/` into your agent's skills folder (Claude Code: `.claude/skills/vidscribe`).

## Limits

- Speech only: music and other sounds aren't described.
- No OCR: agents read on-screen text from frames they take with `ffmpeg`.
- Timing varies by model. Cohere usually gives sentence-level cues. Other models can group about 30 seconds of speech in one cue.

Design decisions: [docs/decisions/](docs/decisions/).

## Contributing

Issues and PRs are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT. The models, ffmpeg and yt-dlp come under their own licenses: [docs/usage.md](docs/usage.md#licenses).
