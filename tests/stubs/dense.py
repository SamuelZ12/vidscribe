"""Dense speech without a model. Every second of the audio holds its own number as a constant level, and Whisper needs $TOKENS
(30) tokens to write it down (900 for second $HOPELESS). Like Whisper, write() stops at 224
tokens, wherever that is. Of a piece of 4 s or more with second $UNSURE it is unsure, and writes only the first word."""
import os

import numpy as np


def readings(samples):  # ten a second
    return np.rint(np.asarray(samples)[::1600] * 32768 / 100).astype(int)


def unsure(samples):
    return len(samples) >= 4 * 16000 and int(os.environ.get('UNSURE', -1)) in readings(samples)


def write(samples):
    numbers = readings(samples)
    if unsure(samples):
        numbers = numbers[:1]
    words, tokens = [], 0
    for n in numbers:
        tokens += (900 if str(n) == os.environ.get('HOPELESS') else int(os.environ.get('TOKENS', 30))) / 10
        if tokens > 224:
            return ''.join(words), [1] * 224
        if f' s{n}' not in words[-1:]:
            words.append(f' s{n}')
    return ''.join(words), [1] * int(tokens)
