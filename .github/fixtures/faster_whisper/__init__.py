"""Keep the installed tokenizer but record Turbo requests instead of downloading 1.6 GB in CI."""
import os
from pkgutil import extend_path
from types import SimpleNamespace

__path__ = extend_path(__path__, __name__)
from .utils import available_models


def download_model(name):
    return name


class WhisperModel:
    def __init__(self, path, **kwargs):
        self.name = path
        self.model = SimpleNamespace(is_multilingual=True)


class BatchedInferencePipeline:
    def __init__(self, model):
        self.model = model

    def transcribe(self, audio, *, language, hotwords, multilingual, **kwargs):
        with open(os.environ['WHISPER_CALLS'], 'a') as log:
            print(self.model.name, language, hotwords, multilingual, file=log)
        return [], None
