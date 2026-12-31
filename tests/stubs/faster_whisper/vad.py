from . import QUIET


def VadOptions(**options):
    return options


def get_speech_timestamps(audio, options):
    return [dict(start=0, end=len(audio))] if abs(audio).max() > QUIET else []
