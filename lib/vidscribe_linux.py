"""Linux speech backends. Both yield cues with start and end in seconds."""
from html import escape
from itertools import islice
import json
from pathlib import Path
import sys
import wave

import numpy as np


def pieces(audio, most=35):  # up to most seconds, cut at the quietest 0.1 s of the last 5 s
    while audio.tell() < audio.getnframes():
        start = audio.tell()
        samples = np.frombuffer(audio.readframes(most * 16000), '<i2').astype(np.float32) / 32768
        if audio.tell() < audio.getnframes():
            energy = (samples[(most - 5) * 16000:] ** 2).reshape(-1, 1600).sum(1)
            end = (most - 5) * 16000 + 1600 * int(energy.argmin())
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


def cohere(audio, language, cues, diagnostics):
    import torch
    from transformers import AutoModelForSpeechSeq2Seq, AutoProcessor

    if not torch.cuda.is_available():
        raise RuntimeError('no usable GPU')
    root = Path(sys.prefix) / 'cohere'
    dtype = torch.bfloat16 if torch.cuda.is_bf16_supported(including_emulation=False) else torch.float16
    processor = AutoProcessor.from_pretrained(root, local_files_only=True)
    model = AutoModelForSpeechSeq2Seq.from_pretrained(root, dtype=dtype, local_files_only=True).to('cuda').eval()
    stops = {model.generation_config.eos_token_id, model.generation_config.pad_token_id}

    @torch.inference_mode()
    def run(group):
        inputs = processor.apply_transcription_request(
            [samples for _, samples in group], language=language, transcript_mode='clean').to('cuda', dtype=dtype)
        limit = 32 + int(25 * max(len(samples) for _, samples in group) / 16000)
        output = model.generate(**inputs, return_alignment_logits=True, do_sample=False, max_new_tokens=limit)
        texts = processor.decode(output.sequences, skip_special_tokens=True)
        aligned = processor.align_word_timestamps(texts, output.alignment_logits, inputs['attention_mask'], language=language)
        full = output.sequences.shape[1] - inputs['decoder_input_ids'].shape[1] >= limit
        for (start, samples), text, times, last in zip(group, texts, aligned, output.sequences[:, -1].tolist(), strict=True):
            end = start + len(samples) / 16000
            if full and last not in stops:
                warnings.append(f'warning: transcript cut off in {timestamp(start)[:8]}-{timestamp(end)[:8]}')
            words = [dict(word=w['text'], start=start + w['timestamp'][0], end=start + w['timestamp'][1])
                     for w in times['chunks'] if w['text'].strip()]
            if text:
                segments.extend(cues(text, words, start, end))

    # An H100 peaked at 9.5 GB with 32 pieces at a time and 18.1 GB with 128. Smaller cards halve the batch until it fits.
    size = 128 if torch.cuda.mem_get_info()[0] >= 24e9 else 32
    source, segments, warnings = pieces(audio), [], []
    group = list(islice(source, size))
    while group:
        try:
            run(group[:size])
            group = group[size:] or list(islice(source, size))
            continue
        except torch.OutOfMemoryError:
            size = min(size, len(group)) // 2
            if not size:
                raise
        torch.cuda.empty_cache()
    for warning in warnings:  # only once the whole file worked: a failure reruns it on the CPU
        print(warning, file=diagnostics)
    return segments


def whisper_language(language):
    from faster_whisper.tokenizer import _LANGUAGE_CODES
    import pycountry

    if not language:
        return None
    name = language.lower()
    code = {'mandarin': 'zh', 'cantonese': 'yue', 'filipino': 'tl', 'fil': 'tl',
            'javanese': 'jw', 'jv': 'jw', 'hawaiian': 'haw',
            # names Whisper uses that pycountry lacks or gives another code
            'castilian': 'es', 'flemish': 'nl', 'greek': 'el', 'haitian creole': 'ht', 'letzeburgesch': 'lb',
            'malay': 'ms', 'moldavian': 'ro', 'moldovan': 'ro', 'myanmar': 'my', 'nepali': 'ne', 'nynorsk': 'nn',
            'occitan': 'oc', 'pashto': 'ps', 'punjabi': 'pa', 'sinhalese': 'si', 'swahili': 'sw',
            'valencian': 'ca'}.get(name, name)
    if code not in _LANGUAGE_CODES:
        try:
            code = pycountry.languages.lookup(code).alpha_2
        except (LookupError, AttributeError):
            pass
    if code not in _LANGUAGE_CODES:
        sys.exit(f'vidscribe: Whisper does not know language {language!r}')
    return code


def cuda_ready():
    import ctypes
    import ctranslate2

    try:
        if not ctranslate2.get_cuda_device_count() or 'float16' not in ctranslate2.get_supported_compute_types('cuda'):
            return False
        ctypes.CDLL('libcublas.so.12')
        ctypes.CDLL('libcudnn.so.9')
    except (OSError, RuntimeError):
        return False
    return True


def whisper(audio, model, language, context, diagnostics):
    from faster_whisper import BatchedInferencePipeline, WhisperModel, available_models, download_model
    from faster_whisper.vad import VadOptions, get_speech_timestamps

    if model not in available_models():
        sys.exit('vidscribe: unknown Linux model')
    language = whisper_language(language)
    if model.endswith('.en') or model.startswith('distil-'):
        if language not in (None, 'en'):
            sys.exit('vidscribe: English-only model')
        language = 'en'
    path = download_model(model)
    samples = np.frombuffer(audio.readframes(audio.getnframes()), '<i2').astype(np.float32)
    samples /= 32768
    audio.rewind()
    # faster-whisper's default drops quiet speakers with its voice detector and then joins the rest into 30 s chunks, where
    # Whisper skips some of it. So give it pieces of up to 10 s, leaving out only those below -60 dB.
    spans = [dict(start=start, end=start + len(piece) / 16000) for start, piece in pieces(audio, 10)
             if np.abs(piece).max() > 0.001]
    if not spans:
        return []

    # The part of a span with a voice, and 1 s around it. Under 0.1 s of voice is an engine or a bird. The detector hears each span
    # alone and at one level, because next to a loud speaker it misses a quiet one.
    def voiced(span):
        part = samples[int(span['start'] * 16000):int(span['end'] * 16000)]
        part = part * (0.08 / np.sqrt((part ** 2).mean() + 1e-12))
        found = get_speech_timestamps(part, VadOptions(min_speech_duration_ms=100, min_silence_duration_ms=160, speech_pad_ms=1000))
        return [dict(start=span['start'] + found[0]['start'] / 16000, end=span['start'] + found[-1]['end'] / 16000)] if found else []

    def run(device, compute_type):
        engine = WhisperModel(path, device=device, compute_type=compute_type, cpu_threads=4)
        if not engine.model.is_multilingual and language not in (None, 'en'):
            sys.exit('vidscribe: English-only model')
        pipeline = BatchedInferencePipeline(model=engine)

        def cues(spans):
            spans = [v for s in spans for v in voiced(s)]  # in pauses, noise and music Whisper writes "Thank you." or worse
            segments, found = [], []
            for i in range(0, len(spans), 64):  # faster-whisper holds the features of all the pieces it is given
                segments += pipeline.transcribe(
                    samples, clip_timestamps=spans[i:i + 64], language=language, hotwords=context, beam_size=1, batch_size=4,
                    multilingual=language is None and engine.model.is_multilingual)[0]
            for s in segments:
                part = samples[int(s.start * 16000):int(s.end * 16000)]
                redone = []
                # Whisper writes at most 224 tokens per piece (220 with long hotwords). Redo a full one in halves, and one it
                # was unsure of: there it can skip a sentence or repeat a word instead.
                full = len(s.tokens) >= 220
                if (full or s.avg_logprob < -0.7) and len(part) >= 4 * 16000:
                    low, high = len(part) // 4, 3 * len(part) // 4  # cut at the quietest 0.1 s of the middle half
                    energy = np.convolve(part[low:high] ** 2, np.ones(1600), 'valid')
                    middle = s.start + (low + int(energy.argmin()) + 800) / 16000
                    redone = cues([dict(start=s.start, end=middle), dict(start=middle, end=s.end)])
                if full and not redone:
                    print(f'warning: transcript cut off in {timestamp(s.start)[:8]}-{timestamp(s.end)[:8]}', file=diagnostics)
                found += redone or [dict(start=s.start, end=s.end, text=s.text.strip())]
            return [c for c in found if c['text']]

        return cues(spans)

    if cuda_ready():
        try:
            return run('cuda', 'float16')
        except (RuntimeError, OSError):
            print('warning: CUDA inference failed. Retrying on CPU', file=diagnostics)
    return run('cpu', 'int8')


def timestamp(seconds):
    minutes, ms = divmod(round(seconds * 1000), 60000)
    return f'{minutes // 60:02}:{minutes % 60:02}:{ms // 1000:02}.{ms % 1000:03}'


def transcribe(options, cues, diagnostics):
    language = options.get('--language')
    model = options['--model']
    with wave.open(options['--audio']) as audio:
        segments = None
        if model == 'CohereLabs/cohere-transcribe-2.0':
            if not (Path(sys.prefix) / 'cohere').exists():
                sys.exit('vidscribe: full Cohere not installed')
            try:
                segments = cohere(audio, language, cues, diagnostics)
            except Exception as error:  # driver, library and memory errors share no narrower type
                reason = str(error).split('. ')[0].split('\n')[0]
                print(f'warning: GPU transcription failed ({reason}). Using Cohere Transcribe 2 Nano on CPU', file=diagnostics)
                audio.rewind()
        if segments is None and cues:
            segments = list(nano(audio, language, cues, diagnostics))
        elif segments is None:
            segments = whisper(audio, model, language, options.get('--context'), diagnostics)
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
            text = segment['text']
            print(times, escape(text, quote=False) if fmt == 'vtt' else text, '', sep='\n', file=out)
