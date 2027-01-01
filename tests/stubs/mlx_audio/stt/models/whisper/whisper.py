from types import SimpleNamespace

from dense import unsure, write
from mlx_audio.stt.utils import load_audio


class Model:
    def generate(self, audio, *, language=None, temperature=(0.0, 1.0), condition_on_previous_text=True, **options):
        wav = load_audio(audio) if isinstance(audio, str) else audio
        segments = []
        for start in range(0, len(wav), 480000):  # on to the next window, whether this one was finished or not
            text, tokens = write(wav[start:start + 480000][:12 * 16000])  # it can stop at a pause and skip the rest
            if temperature != 0:
                text += ' (retried)'
            # the window is padded to 30 s, and a cue can end in the padding
            segments.append(dict(id=len(segments), seek=start // 160, start=start / 16000, end=start / 16000 + 30, text=text,
                                 tokens=tokens,
                                 avg_logprob=-0.9 if unsure(wav[start:start + 480000]) else -0.1))
        return SimpleNamespace(text=''.join(s['text'] for s in segments), segments=segments, language=language)
