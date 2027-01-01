# ADR-0010: Cohere Transcribe 2 as the default model

## Status
Accepted

## Date
2026-12-09

## Context
Cohere released Transcribe 2 on 2026-12-07: a 2B speech model under Apache 2.0, with 14 languages, word timestamps, per-piece language detection and a "clean" mode that drops fillers. mlx-audio 0.6.10 runs it. In November, the first Cohere Transcribe lost to Qwen3-ASR on English and Mandarin, and it had no timestamps. Transcribe 2 claims to fix both. The [test](../measurements.md#cohere-transcribe-2-default-since-2026-12-09) checked those claims on this Mac:

- English, 64-min MIT talk: 3.96% word error rate, against 5.00% for Qwen3-ASR.
- Mandarin against uploaders' subtitles: 3.21% vs 3.70% (17 min, with English terms), 1.67% vs 6.56% (7 min), and 17.32% vs 17.59% (6 min, with music).
- Short clips, 100 each: FLEURS English 3.78% vs 3.97%, and FLEURS Mandarin 3.72% vs 4.18%. On ASCEND mixed Mandarin–English it scored 12.3% against 11.9%. Most of its extra misses were clips under about 3 s that open in English, which it heard as all English.
- Speed: 26.5 s vs 31.6 s on the talk, and 1.3 to 3.0 s vs 3.0 to 4.0 s on 1 to 5 min X clips (runs alternated).

## Decision
- Default `-m` is `mlx-community/cohere-transcribe-2.0-8bit`, in clean mode with the language detected per 35 s piece.
- vidscribe decodes up to 32 pieces at a time (8 under 16 GB), since upstream decodes one at a time. Each piece gets the 25-tokens-a-second cap from [Long audio](../measurements.md#long-audio-token-budget-not-audio-length), so a repetition loop ends early with a warning.
- srt cues come from the model's word times: one cue per sentence, cut at a clause after 5 s, at 8 s, or at a 1 s pause. The cue text is sliced from the transcript, since the aligner's words drop punctuation and some Chinese characters.
- `-c`, and `-l` with a language outside Cohere's 14, run Qwen3-ASR 1.7B instead, with a note on stderr. Cohere takes no hotwords.

## Alternatives considered
- **Keep Qwen3-ASR.** It covers about 30 languages and takes hotwords, but it is less accurate on every long test above, and slower.
- **Transcribe 2 Nano (450M).** About twice as fast, but less accurate than Qwen3-ASR: FLEURS Mandarin 5.57% and ASCEND 18.7%.
- **Verbatim mode.** It keeps "um" and "uh", which most captions leave out: 8.03% on the talk, or 5.02% with fillers removed from both sides.

## Consequences
- Auto-detection covers only Cohere's 14 languages. Speech in another language (Thai, Hindi, Russian, ...) needs `-l <lang>`, or the transcript comes out wrong.
- Since 2026-12-31 `-l` with a language that neither Cohere nor Qwen3-ASR knows (Tamil, Ukrainian, Hebrew, ...) runs Whisper Turbo, as on Linux. Qwen3-ASR wrote Tamil, Bengali and Telugu in Hindi letters without a warning, and Whisper made [fewer errors in Ukrainian and Hebrew](../measurements.md#whisper-in-short-pieces). It takes no hotwords on Mac.
- `-l en` no longer keeps English terms in Latin script for Hindi speech. Use `-m mlx-community/Qwen3-ASR-1.7B-8bit -l en` for that.
- Cue ends follow speech, so trailing applause or music no longer means the transcript ended early. The "ends early" check now runs only for Qwen3-ASR.
- Needs mlx-audio 0.6.10 or later. The Qwen3-ASR hooks still apply there: 5.00% on the talk, against 4.95% on 0.5.7.
