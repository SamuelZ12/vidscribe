"""mlx-audio's command line, as far as Whisper uses it: options the model's generate() does not name are dropped."""
import argparse
import inspect
import json


def main():
    from mlx_audio.stt.models.whisper.whisper import Model
    parser = argparse.ArgumentParser()
    for name in ('model', 'audio', 'output-path', 'format', 'max-tokens', 'max-parallel-segments'):
        parser.add_argument('--' + name)
    parser.add_argument('--language', default='en')
    parser.add_argument('--gen-kwargs', type=json.loads, default={})
    args = vars(parser.parse_args())
    path = args.pop('output_path') + '.' + args['format']
    args.update(args.pop('gen_kwargs'))
    model = Model()
    known = inspect.signature(model.generate).parameters
    out = model.generate(args.pop('audio'), generation_stream=None, **{k: v for k, v in args.items() if k in known})
    with open(path, 'w') as f:
        if args['format'] == 'txt':
            f.write(out.text)
        else:
            json.dump(dict(text=out.text, segments=out.segments), f)
