"""A voice detector for the stubs. Like the real one it misses what is far quieter than the loudest part of the audio it is given.
Noise is audio whose samples cancel out: it takes the first moment of that for a voice, as the real one can."""
import numpy as np


def speech(samples, min_speech_duration_ms=0, speech_pad_ms=400, **options):
    seconds = [samples[i:i + 16000] for i in range(0, len(samples), 16000)]
    level = max(0.02, np.abs(samples).max() / 4)
    found = [(i * 16000, (i + 1) * 16000) for i, s in enumerate(seconds) if abs(s.mean()) > level]
    if not found and min_speech_duration_ms <= 32:
        found = [(0, 512)]
    pad = speech_pad_ms * 16
    return [dict(start=max(0, start - pad), end=min(len(samples), end + pad)) for start, end in found]
