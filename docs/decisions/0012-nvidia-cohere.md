# ADR-0012: Full Cohere Transcribe 2 on NVIDIA, as an opt-in install

## Status
Accepted

## Date
2026-12-31

## Context

[ADR-0011](0011-linux-speech.md) sent NVIDIA users to Whisper Turbo. On an [H100](../measurements.md#nvidia-h100) Turbo matched the default on English but made about four times as many errors on Mandarin. The full Cohere model, already the Mac default, had the best Mandarin score and was too slow on a CPU.

## Decision

`./install.sh --nvidia` adds PyTorch, Transformers and the full model on x86_64 Linux, and makes that model the default. `-m whisperian/cohere-transcribe-2.0-nano-onnx` still selects Nano. The standard install does not change.

It uses the same pieces, clean mode, language detection and cue builder as the other defaults. It starts with 128 pieces at a time when 24 GB is free and 32 otherwise, and halves that when memory runs out. If the GPU is missing, too full or fails, vidscribe warns and runs Nano on the CPU.

## Alternatives considered

- **Make it part of the standard install**: 9.8 GB instead of about 1 GB, for a GPU most Linux users do not have.
- **vLLM**: built for many requests at once. vidscribe runs one file per process.
- **Keep recommending Turbo**: the same speed on English, but about six times as many Mandarin errors. `-m turbo` still works.

## Consequences

Loading PyTorch and the model takes most of a short run, so Nano is faster on short clips (1.3 s against 7.7 s for 10 s of speech). PyTorch, torchaudio and Transformers are pinned to the tested versions. CI has no GPU: it checks only the fallback to Nano. GPU changes need a manual run.
