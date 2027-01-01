# ADR-0011: Cohere Transcribe 2 Nano on Linux

## Status
Accepted. [ADR-0012](0012-nvidia-cohere.md) replaces its NVIDIA advice.

## Date
2026-12-17

## Context

MLX requires Apple Silicon. The first Linux consumer runs in a four-vCPU VM without a GPU. The [test](../measurements.md#linux-speech-models) required at most 6% word error rate on MIT's "How to Speak" and at least 5× real time, including the URL download.

## Decision

Use [Cohere Transcribe 2 Nano in ONNX Runtime](https://huggingface.co/whisperian/cohere-transcribe-2.0-nano-onnx) with NumPy audio features. Five four-CPU ARM Linux runs scored 3.90% on the WAV at 16.86 to 22.79×. The URL run scored 3.92% at 29.08×. Nano keeps the Mac default's clean mode, 14 languages, language detection per piece and word times. Both use the same sentence cue builder. The installer pins the community export and checks the hashes of its unpacker and alignment code before use.

On Linux `-c` and `-l` outside those languages select faster-whisper Large v3 Turbo. It accepts hotwords and covers roughly 100 languages. `-m turbo` also selects it directly. Keep the Mac defaults in [ADR-0010](0010-cohere-transcribe-2-default.md).

## Alternatives considered

- The full Cohere model matched the Mac on Mandarin (1.67% versus Nano ONNX at 2.62%) but stayed below 2× on English. Nano in Transformers made 16 fewer word errors than Nano ONNX. It needed 1.87 GB rather than 0.70 GB and missed the speed target on one run even without download.
- Parakeet ran at 30× but missed the accuracy target and cannot transcribe Mandarin. Moonshine and whisper.cpp missed both targets. Turbo scored 3.96% with faster-whisper but was slower, larger and less accurate on Mandarin.

## Consequences

The CPU install does not require PyTorch. Whisper weights download only on first use. Its segments are longer than Nano's cues, and it detects the language per segment.

For NVIDIA, recommend `-m turbo` for English on a compatible CUDA installation. It uses the same fallback without adding a server or another model stack. [faster-whisper's benchmark](https://github.com/SYSTRAN/faster-whisper#benchmark) used large-v2, not Turbo, on an RTX 3070 Ti. It establishes the CUDA path, not this CLI's speed. We [measured this CLI on an H100](../measurements.md#nvidia-h100) on 2026-12-31: 262× on English at 4.08% word error rate, but 10.13% character error rate on Mandarin, where Nano on the CPU scored 2.62%. [CTranslate2's ARM wheels](https://opennmt.net/CTranslate2/hardware_support.html) are CPU-only. [Cohere's H100 results](https://huggingface.co/CohereLabs/cohere-transcribe-2.0#serving-and-high-throughput-inference) favor full Cohere for a throughput-oriented server: 3,969× with word times, using [vLLM tuned for concurrent requests](https://huggingface.co/CohereLabs/cohere-transcribe-2.0-vllm). That is not single-file latency on a laptop. No GPU or Linux x86 timing was available when this was decided.

Since 2026-12-31 Whisper gets pieces of up to 10 s cut at quiet points instead of the 30 s chunks of faster-whisper's voice detector, which [lost quiet speakers and speech after pauses](../measurements.md#whisper-in-short-pieces). A voice detector, run on each piece alone, leaves out the parts where nobody speaks. It takes three to four times as long on a CPU.
