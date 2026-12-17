"""Linux speech backends. Both yield cues with start and end in seconds."""
import json
from pathlib import Path
import sys
import wave

import numpy as np


def pieces(audio):
    while audio.tell() < audio.getnframes():
        start = audio.tell()
        samples = np.frombuffer(audio.readframes(35 * 16000), '<i2').astype(np.float32) / 32768
        if audio.tell() < audio.getnframes():
            energy = (samples[30 * 16000:-1600] ** 2).reshape(-1, 1600).sum(1)
            end = 30 * 16000 + 1600 * int(energy.argmin())
            samples = samples[:end]
            audio.setpos(start + end)
        yield start / 16000, samples


def features(samples, window, mel, config):
    # Match the export's centered STFT and per-bin normalization, without PyTorch.
    x = np.pad(samples, (0, max(0, 320 - len(samples))))
    x += np.random.default_rng(len(x)).standard_normal(len(x), dtype=np.float32) * config['dither']
    x[1:] -= config['preemphasis'] * x[:-1]
    frames = np.lib.stride_tricks.sliding_window_view(np.pad(x, 256), 512)[::160]
    power = np.abs(np.fft.rfft(frames * window)) ** 2
    values = np.log(power @ mel.T + 2**-24)
    valid = values[:-1]
    values[:-1] = (valid - valid.mean(0)) / (valid.std(0, ddof=1) + 1e-5)
    values[-1] = 0
    return values[None], np.arange(len(values))[None, :] < len(valid)


def decode(decoder, cache, mask, prompt, config, limit):
    cache['cross_bias'] = np.where(mask[:, None, None, :], np.float32(0), np.float32(-1e4))
    past = [i.name for i in decoder.get_inputs() if i.name.startswith('past_key_values.')]
    cache.update({key: np.empty((1, 4, 0, 128), np.float32) for key in past})
    position, tokens = 0, []
    for _ in range(limit):
        positions = np.arange(position, position + len(prompt))[None]
        logits, *state = decoder.run(None, dict(cache, input_ids=np.array([prompt]), position_ids=positions))
        token = int(logits[0, -1].argmax())
        if token == config['eos_token_id']:
            break
        position += len(prompt)
        prompt = [token]
        tokens.append(token)
        cache.update(zip(past, state, strict=True))
    return tokens


def nano(audio, language, cues, diagnostics):
    import onnxruntime as ort
    from tokenizers import Tokenizer
    from vidscribe_nano import word_timestamps

    root = Path(word_timestamps.__file__).parent
    config = json.loads((root / 'config.json').read_text())['onnx_bundle']
    tokenizer = Tokenizer.from_file(str(root / 'tokenizer.json'))
    aligner = word_timestamps.WordAligner(root, tokenizer, json.loads((root / 'processor_config.json').read_text()))
    tables = np.fromfile(root / 'frontend.f32', dtype='<f4')
    window, mel = np.pad(tables[:400], (56, 56)), tables[400:].reshape(128, -1)
    prompt = config['prompts'][language or 'auto']['clean']

    def session(graph, threads=4):
        opts = ort.SessionOptions()
        opts.intra_op_num_threads = threads
        opts.inter_op_num_threads = 1
        opts.enable_cpu_mem_arena = graph == 'decoder/model.onnx'
        opts.add_session_config_entry('session.intra_op.allow_spinning', '0')
        return ort.InferenceSession(str(root / graph), opts, providers=['CPUExecutionProvider'])

    encoder = session('encoder/model_with_timestamps.onnx')
    init = session('cache_init/model.onnx')
    decoder = session('decoder/model.onnx', 2)
    alignment = session('alignment/model.onnx')
    for start, samples in pieces(audio):
        end = start + len(samples) / 16000
        values, mask = features(samples, window, mel, config)
        hidden, valid, times, boundaries = encoder.run(None, {'input_features': values, 'input.attention_mask': mask})
        cross = init.run(None, {'encoder_outputs.last_hidden_state': hidden, 'encoder_outputs.attention_mask': valid})
        cache = {o.name: v for o, v in zip(init.get_outputs(), cross)}
        limit = min(config['max_length'] - len(prompt), 32 + int(25 * (end - start)))
        tokens = decode(decoder, cache, valid, prompt, config, limit)
        if len(tokens) == limit:
            print(f'warning: transcript cut off in {timestamp(start)[:8]}-{timestamp(end)[:8]}', file=diagnostics)
        text = tokenizer.decode(tokens).strip()
        if not text:
            continue
        logits = alignment.run(None, dict(input_features=values, attention_mask=mask,
                                          timestamp_hidden=times, boundary_hidden=boundaries))
        scores = {o.name: v for o, v in zip(alignment.get_outputs(), logits)}
        words, _ = aligner.align(text, language or 'auto', scores, int(mask.sum()), start)
        yield from cues(text, [w for w in words if w['start'] is not None and w['word'].strip()], start, end)


def whisper_language(language):
    from faster_whisper.tokenizer import _LANGUAGE_CODES
    import pycountry

    if not language:
        return None
    name = language.lower()
    code = {'mandarin': 'zh', 'cantonese': 'yue', 'filipino': 'tl', 'javanese': 'jw', 'hawaiian': 'haw'}.get(name, name)
    if code not in _LANGUAGE_CODES:
        try:
            code = pycountry.languages.lookup(code).alpha_2
        except (LookupError, AttributeError):
            pass
    if code not in _LANGUAGE_CODES:
        sys.exit(f'vidscribe: Whisper does not know language {language!r}')
    return code


def whisper(audio, model, language, context):
    from faster_whisper import BatchedInferencePipeline, WhisperModel, available_models
    import ctranslate2

    if model not in available_models():
        sys.exit('vidscribe: unknown Linux model')
    language = whisper_language(language)
    cuda = ctranslate2.get_cuda_device_count() > 0
    engine = WhisperModel(model, device='cuda' if cuda else 'cpu', compute_type='float16' if cuda else 'int8', cpu_threads=4)
    samples = np.frombuffer(audio.readframes(audio.getnframes()), '<i2').astype(np.float32) / 32768
    segments, _ = BatchedInferencePipeline(model=engine).transcribe(
        samples, language=language, hotwords=context, beam_size=1, batch_size=4)
    for segment in segments:
        if segment.text.strip():
            yield dict(start=segment.start, end=segment.end, text=segment.text.strip())


def timestamp(seconds):
    minutes, ms = divmod(round(seconds * 1000), 60000)
    return f'{minutes // 60:02}:{minutes % 60:02}:{ms // 1000:02}.{ms % 1000:03}'


def transcribe(options, cues, diagnostics):
    language = options.get('--language')
    model = options['--model']
    with wave.open(options['--audio']) as audio:
        if cues:
            if model != 'whisperian/cohere-transcribe-2.0-nano-onnx':
                sys.exit('vidscribe: unknown Linux model')
            segments = list(nano(audio, language, cues, diagnostics))
        else:
            segments = list(whisper(audio, model, language, options.get('--context')))
    fmt = options['--format']
    with open(options['--output-path'] + '.' + fmt, 'w', encoding='utf-8') as out:
        if fmt in ('txt', 'json'):
            text = '\n'.join(s['text'] for s in segments)
            if fmt == 'txt':
                out.write(text)
            else:
                for s in segments:
                    s['duration'] = s['end'] - s['start']
                json.dump(dict(text=text, segments=segments), out, ensure_ascii=False)
            return
        if fmt == 'vtt':
            print('WEBVTT\n', file=out)
        for i, segment in enumerate(segments, 1):
            times = f"{timestamp(segment['start'])} --> {timestamp(segment['end'])}"
            if fmt == 'srt':
                print(i, file=out)
                times = times.replace('.', ',')
            print(times, segment['text'], '', sep='\n', file=out)
