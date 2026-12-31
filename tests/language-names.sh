#!/usr/bin/env bash
# Run Whisper language normalization with the installed backend's language table.
set -euo pipefail
cli="$(cd "$(dirname "$0")/.." && pwd)/bin/vidscribe"
export PATH="$HOME/.local/bin:$PATH"  # where install.sh puts mlx-audio, as in bin/vidscribe
if [[ $OSTYPE == linux* ]]; then
  python="$HOME/.local/share/vidscribe/bin/python"
else
  gen="$(command -v mlx_audio.stt.generate)" || { echo "skip: mlx-audio not installed"; exit 0; }
  python=$(sed -n '1s/^#!//p' "$gen")
fi
PYTHONOPTIMIZE= "$python" - "$cli" <<'PY'
import sys
from pathlib import Path
if sys.platform == "linux":
    sys.path.insert(0, str(Path(sys.argv[1]).resolve().parents[1] / "lib"))
    from vidscribe_linux import whisper_language
src = open(sys.argv[1], encoding="utf-8").read()
code = src[src.index("# --- language normalisation"):src.index("# --- end language normalisation")]
W, Q = "mlx-community/whisper-large-v3-turbo-asr-fp16", "mlx-community/Qwen3-ASR-1.7B-8bit"

def check(model, lang, want):
    sys.argv = ["x", "--model", model] + (["--language", lang] if lang else [])
    try:
        if sys.platform == "linux":
            got = whisper_language(lang)
        else:
            exec(code, {"sys": sys, "AUTO": lang is None})
            got = sys.argv[-1] if lang else len(sys.argv)
    except SystemExit as e:
        got = "error" if e.code and lang in str(e.code) else f"bad exit {e.code!r}"
    assert got == want, f"{model} -l {lang}: got {got!r}, want {want!r}"
    print(f"ok: {model.split('/')[-1]} -l {lang} -> {want}")

check(W, "English", "en")
check(W, "EN", "en")
check(W, "uk", "uk")
check(W, "Ukrainian", "uk")
check(W, "mandarin", "zh")
check(W, "Filipino", "tl")
check(W, "zz", "error")
check(W, "Klingon", "error")
if sys.platform == "linux":
    check(W, None, None)
    check(W, "fil", "tl")
    check(W, "jv", "jw")
    # names from Whisper's own table that pycountry lacks or gives another code
    for name, code in dict(Greek="el", Malay="ms", Nepali="ne", Swahili="sw", Punjabi="pa", Occitan="oc", Pashto="ps",
                           Nynorsk="nn", Myanmar="my", Valencian="ca", Flemish="nl", Letzeburgesch="lb", Moldavian="ro",
                           Moldovan="ro", Sinhalese="si", Castilian="es", **{"Haitian Creole": "ht"}).items():
        check(W, name, code)
else:
    check(W, None, 3)  # argv untouched
    check(Q, "English", "English")
    check(Q, "en", "en")
PY
