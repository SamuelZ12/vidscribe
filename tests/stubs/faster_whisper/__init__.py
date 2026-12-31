from types import SimpleNamespace

from dense import write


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

    def transcribe(self, audio, *, chunk_length=30, **options):
        step, segments = chunk_length * 16000, []
        for start in range(0, len(audio), step):
            text, tokens = write(audio[start:start + step])
            end = min(start + step, len(audio))
            segments.append(SimpleNamespace(start=start / 16000, end=end / 16000, text=text, tokens=tokens))
        return segments, None
