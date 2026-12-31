from types import SimpleNamespace

from dense import unsure, write

QUIET = 0.05


def available_models():
    return ['turbo']


def download_model(name):
    return name


class WhisperModel:
    def __init__(self, *args, **options):
        self.model = SimpleNamespace(is_multilingual=True)


class BatchedInferencePipeline:
    def __init__(self, model):
        pass

    def transcribe(self, audio, *, clip_timestamps=None, chunk_length=30, **options):
        # Like the real one, without clips the voice detector drops quiet speech and a chunk is up to 30 s.
        seconds = len(audio) / 16000
        clips = clip_timestamps or [dict(start=t, end=min(t + chunk_length, seconds)) for t in range(0, int(seconds), chunk_length)]
        segments = []
        for clip in clips:
            part = audio[int(clip['start'] * 16000):int(clip['end'] * 16000)]
            if not clip_timestamps:
                part = part[abs(part) > QUIET]
            text, tokens = write(part)
            segments.append(SimpleNamespace(start=clip['start'], end=clip['end'], text=text, tokens=tokens,
                                            avg_logprob=-0.9 if unsure(part) else -0.1))
        return segments, None
