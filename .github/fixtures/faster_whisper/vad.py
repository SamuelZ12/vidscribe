"""Hears a voice in the test tones, so that Whisper is called."""


def VadOptions(**options):
    return options


def get_speech_timestamps(audio, options):
    return [dict(start=0, end=len(audio))]
