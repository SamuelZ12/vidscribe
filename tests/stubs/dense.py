"""Dense speech without a model. Every second of the audio holds its own number as a constant level, and Whisper needs $TOKENS
(30) tokens to write it down (900 for second $HOPELESS). Like Whisper, write() stops at 224 tokens, wherever that is."""
import os

import numpy as np


def write(samples):
    numbers = np.rint(np.asarray(samples)[::1600] * 32768 / 100).astype(int)  # ten readings a second
    words, tokens = [], 0
    for n in numbers:
        tokens += (900 if str(n) == os.environ.get('HOPELESS') else int(os.environ.get('TOKENS', 30))) / 10
        if tokens > 224:
            return ''.join(words), [1] * 224
        if f' s{n}' not in words[-1:]:
            words.append(f' s{n}')
    return ''.join(words), [1] * int(tokens)
