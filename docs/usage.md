# Usage

```
vidscribe <file-or-URL> [-o DIR] [-l LANG] [-f txt|srt|vtt|json] [-c "hotwords"] [-m MODEL] [-a] [--timed] [--preview]
vidscribe -h | --help | -v | -V | --version
```

- With no arguments, vidscribe shows its path, model, output directory and missing tools. `-v`, `-V` and `--version` print the short Git revision, or `dev` outside a checkout.
- `--timed` selects `-f srt` and prints the total cue count, duration when available and each cue with its start time in whole seconds. Use the file for exact timestamps. `-a --timed` works on audio alone.
- `--preview` limits plain or timed text on stdout to 1200 characters. Only a truncated preview adds the total length and full file path. The files never change with this flag.
- Paths and diagnostics go to stderr. Exit status 0 means success, including no speech detected. Status 1 means processing failed. Status 2 means invalid arguments.
- Transcripts go to `/tmp/vidscribe/transcripts/<name>.<fmt>`; txt is also printed to stdout. Use `-o DIR` to keep them elsewhere. A later file with the same name replaces them, also when it comes from another folder: give each its own `-o DIR` if you need both files. What a run prints is always its own transcript.
- A playlist, podcast feed, channel or post with several videos gives its first item only. A warning on stderr names the number of items when the site tells it.
- If the site stops serving pieces of a stream, vidscribe retries for about a minute, then goes on without them and warns that parts of the transcript may be missing and later cue times may be early. If more than half of the pieces are missing, the run fails.
- A video input (a video stream, checked with ffprobe; URLs are downloaded as video, up to 720p) writes srt + txt and prints `video: <path>` to stderr, so an agent can look at the picture with `ffmpeg`. Downloaded videos are saved as `/tmp/vidscribe/videos/<id>.<ext>`; a local file is used where it is. Cue times follow the video, also when its audio starts late or has a gap. If a file has several audio tracks, one is transcribed and a warning lists them. If the audio timestamps jump, as in recordings joined end to end, all speech is kept and a warning says that cue times may be off. Audio files, including mp3/m4a with cover art, give a transcript only.
- A video with no audio track gets empty srt and txt files and its video path. Transcript-only runs require audio.
- `-a`/`--audio-only`: transcript only; URLs ask yt-dlp for audio only. `-f vtt|json` also gives a transcript only.
- Picture modes `-v`, `--at` and `--scan` were removed in November 2026 ([ADR-0009](decisions/0009-drop-picture-commands.md)). To keep using them, check out the `v1` tag.
- The default is [Cohere Transcribe 2 Nano on Linux](decisions/0011-linux-speech.md) and full Cohere Transcribe 2 on [Mac](decisions/0010-cohere-transcribe-2-default.md) and [NVIDIA installs](decisions/0012-nvidia-cohere.md). All know 14 languages: English, Chinese, Japanese, Korean, Vietnamese, Arabic, German, French, Italian, Spanish, Portuguese, Dutch, Polish and Greek. srt cues follow its word times, one sentence each.
- The language is detected separately in every ~35 s piece, so mixed-language media and music breaks need no flag. `-l zh|en|...` (or the full name, `-l Chinese`) forces one language. For another language (`-l th`, `-l Hindi`) or hotwords (`-c "Letta, Qwen"`), vidscribe switches models and tells you on stderr. Cohere does not take hotwords.
- Linux switches to faster-whisper Large v3 Turbo. `-m turbo` selects it directly. In auto mode it detects the language of each segment. Pass a name or code to force it, for example `-l Ukrainian`, `-l uk` or `-l ukr`. Unknown languages stop the run. Hotwords bias decoding but do not guarantee a spelling. On four CPU cores Whisper takes about half the length of the recording, so plan 30 minutes for an hour. Its short pieces cost 2 to 3 points of word errors where speech never pauses.
- Mac switches to Qwen3-ASR 1.7B, which adds Cantonese, Czech, Danish, Filipino, Finnish, Hindi, Hungarian, Indonesian, Macedonian, Malay, Persian, Romanian, Russian, Swedish, Thai and Turkish. For any other language, such as `-l uk` or `-l ta`, it switches to Whisper Turbo (`mlx-community/whisper-large-v3-turbo-asr-fp16`, ~1.6 GB on first use). A language Whisper does not know either stops the run with exit 2 before any download. So does `-m mlx-community/Qwen3-ASR-1.7B-8bit` with a language it does not know. `-m mlx-community/Qwen3-ASR-1.7B-8bit -l en` keeps English terms in Hindi speech in Latin script. `-m` also accepts other mlx-audio models. With Whisper, use a language name or code as on Linux. On Mac, Whisper ignores `-c` and says so. Its voice detector is a 2 MB download. If that fails, vidscribe warns and Whisper may invent words in pauses. A small Whisper model in heavy noise repeats itself more than it did before December 31, 2026: use Turbo there.
- Long media is transcribed to the end. Applause or music can show up as a short run of one repeated word ("oh, oh, oh"). `warning: transcript cut off in 00:12:03-00:12:09` means the model got stuck there (almost always such a loop): that stretch keeps only its first words, and the rest of the file is unaffected. Whisper gets pieces of up to 10 s, because it skips speech in longer ones, and only the parts where a voice detector hears speech, because it invents words in pauses and noise. In music it can still write "Thank you." or a subtitle credit. In a very dense language such as Telugu even that can be too long, so vidscribe redoes such a piece in halves and gives the same warning for one that still does not fit. With Qwen3-ASR, a `WARNING: last cue ... < duration` line means the transcript ends before the media does: either the model stopped early or there is no speech near the end.
- Old outputs in `/tmp/vidscribe` (transcripts, videos, and v1's frames folders) are pruned after 3 days, checked at the start of each run.

## Install

### Linux

Use x86_64 or arm64 Linux with glibc, Python 3.11+ including `venv`, and `ffmpeg` with `ffprobe`. On Ubuntu 24.04, install `python3-venv ffmpeg` with apt. If running as root on Debian or Ubuntu, `./install.sh` runs that step too. Otherwise run the installer as your own user. It needs no root access if those packages are present.

`./install.sh` creates a virtual environment under `~/.local/share/vidscribe`, installs yt-dlp, ONNX Runtime and faster-whisper, and unpacks the pinned Nano export there. It links the CLI to `~/.local/bin/vidscribe`. Keep the checkout and rerun the installer after dependency changes. For full YouTube support install [Deno](https://deno.com/) on `PATH`. The first Whisper run downloads its weights to the Hugging Face cache (~1.6 GB for Turbo). For local files, Nano works offline after installation.

**NVIDIA.** On x86_64 Linux run `./install.sh --nvidia`. It adds PyTorch, which brings its own CUDA libraries, and the full Cohere Transcribe 2 model, which becomes the default. Allow 10 GB of disk and about 5 GB of free GPU memory. On an [H100](measurements.md#nvidia-h100) it transcribed a 64-minute talk in 15 s and made fewer Mandarin errors than Nano or Turbo. No other NVIDIA card has been tested. If the GPU is missing or too full, vidscribe warns and uses Nano on the CPU. For clips under a minute or so, `-m whisperian/cohere-transcribe-2.0-nano-onnx` is faster because it loads less. Rerunning `./install.sh` keeps the NVIDIA install. To go back, remove `~/.local/share/vidscribe` and run it again.

**Whisper Turbo on NVIDIA.** This needs CUDA 12 cuBLAS and cuDNN 9 on the library path. Run `vidscribe talk.mp4 -m turbo --timed`. faster-whisper uses CUDA float16 when CTranslate2 and these libraries are available. Otherwise it uses CPU int8. Set `CUDA_VISIBLE_DEVICES=''` to force CPU. Nano always uses the CPU. On the H100, before Whisper got 10 s pieces, Turbo was as fast as full Cohere on English but made about six times as many errors on Mandarin. See [faster-whisper's GPU requirements](https://github.com/SYSTRAN/faster-whisper#gpu) and [CTranslate2 hardware support](https://opennmt.net/CTranslate2/hardware_support.html). The ARM Linux wheels are CPU-only.

Uninstall by removing `~/.local/bin/vidscribe` and `~/.local/share/vidscribe`. Whisper weights stay in the Hugging Face cache.

### Mac

Requirements: an Apple Silicon Mac (M1 or later; MLX doesn't run on Intel or Linux), `uv`, `ffmpeg` (with `ffprobe`), `yt-dlp`, [`mlx-audio`](https://github.com/Neywa-Labs/mlx-audio), and `python3` to write the txt transcript of a video (standard library only; the Xcode Command Line Tools one is enough).

`install.sh` runs `brew install uv ffmpeg yt-dlp` and `uv tool install --force 'mlx-audio>=0.6.10' --prerelease=allow`, then symlinks `bin/vidscribe` into `~/.local/bin`. To install by hand, run those two commands and put `bin/vidscribe` anywhere on your `PATH`; the script finds `mlx_audio.stt.generate` on `PATH` and also adds `~/.local/bin` and `/opt/homebrew/bin` itself.

Uninstall: `rm ~/.local/bin/vidscribe` and `uv tool uninstall mlx-audio`. The model stays in the Hugging Face cache (`~/.cache/huggingface`) until you delete it.

## Environment

- `VIDSCRIBE_MODEL`: default model (same as `-m`).
- `VIDSCRIBE_OUTDIR`: transcript folder (same as `-o`).

## Licenses

The Linux default uses [Whisperian's ONNX export](https://huggingface.co/whisperian/cohere-transcribe-2.0-nano-onnx) of [Cohere Transcribe 2 Nano](https://huggingface.co/CohereLabs/cohere-transcribe-2.0-nano) under Apache 2.0. The installer keeps the export's license and notice with the model. `./install.sh --nvidia` adds [`CohereLabs/cohere-transcribe-2.0`](https://huggingface.co/CohereLabs/cohere-transcribe-2.0), also Apache 2.0. [faster-whisper](https://github.com/SYSTRAN/faster-whisper) and the [Turbo weights](https://huggingface.co/dropbox-dash/faster-whisper-large-v3-turbo) are MIT.

`mlx-community/cohere-transcribe-2.0-8bit` (Mac default) is converted from [`CohereLabs/cohere-transcribe-2.0`](https://huggingface.co/CohereLabs/cohere-transcribe-2.0), Apache 2.0. `mlx-community/Qwen3-ASR-1.7B-8bit` is converted from [`Qwen/Qwen3-ASR-1.7B`](https://huggingface.co/Qwen/Qwen3-ASR-1.7B), Apache 2.0. `mlx-community/whisper-large-v3-turbo-asr-fp16` is converted from OpenAI's [`whisper-large-v3-turbo`](https://huggingface.co/openai/whisper-large-v3-turbo), MIT (the original's; the MLX copy states none). `ffmpeg` and `yt-dlp` come under their own licenses.
