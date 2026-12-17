"""Install the pinned Nano export and its alignment helper inside the venv."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import sysconfig
import tempfile

from huggingface_hub import snapshot_download

REVISION = '0f160e8363f4febc59b4d8524a12239995f25b5f'
SCRIPTS = {
    'unpack.py': '4b01e7992bbae3c0cea7ca8910639b2c39f225bf5a0e5caef4e59d8e0b4fb67d',
    'word_timestamps.py': '6385d98bff0ae34cba4faff48be6449ed6c0bf550b030c77673fcdb51fa173db',
}

site = Path(sysconfig.get_path('purelib'))
model = Path(sys.prefix) / REVISION
if not model.exists():
    with tempfile.TemporaryDirectory(dir=sys.prefix) as tmp:
        source = Path(tmp) / 'download'
        snapshot_download('whisperian/cohere-transcribe-2.0-nano-onnx', revision=REVISION, local_dir=source)
        for name, digest in SCRIPTS.items():
            if hashlib.sha256((source / name).read_bytes()).hexdigest() != digest:
                sys.exit(f'error: checksum mismatch for {name}')
        dest = Path(tmp) / 'model'
        subprocess.run([sys.executable, '-I', source / 'unpack.py', '--source', source,
                        '--output', dest, '--timestamps'], check=True)
        shutil.copyfile(source / 'word_timestamps.py', dest / 'word_timestamps.py')
        dest.rename(model)

helper = model / 'word_timestamps.py'
if not helper.is_file() or hashlib.sha256(helper.read_bytes()).hexdigest() != SCRIPTS[helper.name]:
    sys.exit(f'error: damaged model. Move {model} aside and rerun ./install.sh')

for name, target in [('vidscribe_linux.py', Path(__file__).with_name('vidscribe_linux.py')),
                     ('vidscribe_nano', model)]:
    link = site / name
    temp = link.with_suffix('.new')
    temp.unlink(missing_ok=True)
    temp.symlink_to(target)
    os.replace(temp, link)
