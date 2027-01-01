import os

from voice import speech


class Detector:
    def get_speech_timestamps(self, audio, sample_rate, **options):
        return speech(audio, **options)


def load_model(path):
    if os.environ.get('OFFLINE'):
        raise OSError('no network')
    return Detector()
