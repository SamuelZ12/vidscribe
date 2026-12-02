#!/usr/bin/env bash
# Runs bin/vidscribe's --language normalisation (#22) with mlx-audio's Python, which holds Whisper's language table.
set -euo pipefail
cli="$(cd "$(dirname "$0")/.." && pwd)/bin/vidscribe"
export PATH="$HOME/.local/bin:$PATH"  # where install.sh puts mlx-audio, as in bin/vidscribe
gen="$(command -v mlx_audio.stt.generate)" || { echo "skip: mlx-audio not installed"; exit 0; }
PYTHONOPTIMIZE= "$(sed -n '1s/^#!//p' "$gen")" - "$cli" <<'PY'
import sys
src = open(sys.argv[1], encoding="utf-8").read()
code = src[src.index("# --- language normalisation"):src.index("# --- end language normalisation")]
W, Q = "mlx-community/whisper-large-v3-turbo-asr-fp16", "mlx-community/Qwen3-ASR-1.7B-8bit"

def check(model, lang, want):
    sys.argv = ["x", "--model", model] + (["--language", lang] if lang else [])
    try:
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
check(W, None, 3)  # argv untouched
check(Q, "English", "English")
check(Q, "en", "en")
PY
