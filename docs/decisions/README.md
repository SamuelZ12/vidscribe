# Decisions

Why the shipped defaults are what they are. An ADR is written when a default changes; ideas checked and dropped without changing one are recorded in [`docs/measurements.md`](../measurements.md).

| ADR | Decision |
|---|---|
| [0001](0001-local-only.md) | Stay local; no hosted video model |
| [0005](0005-no-ocr.md) | No OCR timeline; contact sheets for unnamed moments (sheets removed by 0009) |
| [0006](0006-detect-language-per-piece.md) | Detect the language of every piece by default |
| [0009](0009-drop-picture-commands.md) | Drop sheets, `-v`, `--at` and `--scan`; print the video path for `ffmpeg` |
| [0010](0010-cohere-transcribe-2-default.md) | Cohere Transcribe 2 as the default model; Qwen3-ASR for `-c` and other languages, Whisper for the rest |
| [0011](0011-linux-speech.md) | Linux: Cohere Transcribe 2 Nano on CPU, Whisper Turbo for other languages and hotwords |
| [0012](0012-nvidia-cohere.md) | NVIDIA: full Cohere Transcribe 2, installed with `./install.sh --nvidia` |

ADRs 0002 to 0004, 0007 and 0008 set defaults for the picture commands that 0009 removed. They are kept in the [`v1` tag](https://github.com/SamuelZ12/vidscribe/tree/v1/docs/decisions).

## Considered, not built

- **A hosted video model** (e.g. Gemini behind a flag): paid, and it sends media off the device ([ADR-0001](0001-local-only.md)).
- **OCR of on-screen text into `index.txt`**: with `--at`, agents answered 31/36 questions about moments the speech never names, above the bar set beforehand ([ADR-0005](0005-no-ocr.md)).
- **Word timestamps (forced aligner)**: at most 1 of 72 misses came from frame timing, and the aligner covers only 11 languages ([measurements](../measurements.md#word-timestamps-forced-aligner-not-built)). Cohere Transcribe 2 has its own word times, which since [ADR-0010](0010-cohere-transcribe-2-default.md) set the srt cues.
- **A readable-transcript mode (S1-mini cleanup)**: agents read the raw text fine, and a rewrite could change quoted words; English only ([measurements](../measurements.md#readable-transcript-s1-mini-not-built)).
