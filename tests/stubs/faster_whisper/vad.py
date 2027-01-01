from voice import speech


def VadOptions(**options):
    return options


def get_speech_timestamps(audio, options):
    return speech(audio, **options)
