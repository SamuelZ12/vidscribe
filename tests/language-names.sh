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
import contextlib, io, sys
from pathlib import Path
if sys.platform == "linux":
    sys.path.insert(0, str(Path(sys.argv[1]).resolve().parents[1] / "lib"))
    from vidscribe_linux import whisper_language
lookup = open(sys.argv[1], encoding="utf-8").read().split("LOOKUP='")[1].split("'")[0]  # the Mac's

def check(lang, want):
    try:
        if sys.platform == "linux":
            got = whisper_language(lang)
        else:
            sys.argv = ["-c", lang.lower()]
            with contextlib.redirect_stdout(io.StringIO()) as out:
                exec(lookup, {})
            got = out.getvalue().strip()
    except SystemExit as e:
        got = "error" if e.code == 2 or lang in str(e.code) else f"bad exit {e.code!r}"
    assert got == want, f"-l {lang}: got {got!r}, want {want!r}"
    print(f"ok: -l {lang} -> {want}")

check("English", "en")
check("EN", "en")
check("uk", "uk")
check("Ukrainian", "uk")
check("mandarin", "zh")
check("Filipino", "tl")
check("zz", "error")
check("Klingon", "error")
if sys.platform == "linux":
    check(None, None)
    check("fil", "tl")
    check("jv", "jw")
    # names from Whisper's own table that pycountry lacks or gives another code
    for name, code in dict(Greek="el", Malay="ms", Nepali="ne", Swahili="sw", Punjabi="pa", Occitan="oc", Pashto="ps",
                           Nynorsk="nn", Myanmar="my", Valencian="ca", Flemish="nl", Letzeburgesch="lb", Moldavian="ro",
                           Moldovan="ro", Sinhalese="si", Castilian="es", **{"Haitian Creole": "ht"}).items():
        check(name, code)
PY
