#!/usr/bin/env bash
# Tests the --language normalisation for Whisper models in bin/vidscribe (#22).
# The normalisation code is extracted from the shipped file and run as-is, so
# this tests the real code, not a copy. Needs only python3 (stdlib).
set -euo pipefail
cli="$(cd "$(dirname "$0")/.." && pwd)/bin/vidscribe"

bash -n "$cli"  # the script must still be valid bash

python3 - "$cli" <<'PY'
import io, sys

src = open(sys.argv[1], encoding="utf-8").read().splitlines()
block = []
i = 0
while i < len(src):
    line = src[i]
    if line.startswith("NAMES = dict("):
        while not src[i].rstrip().endswith(")"):
            block.append(src[i]); i += 1
        block.append(src[i]); i += 1
    elif line.startswith("CODES = "):
        block.append(line); i += 1
    elif line.startswith("# --- language normalisation"):
        while not src[i].startswith("# --- end language normalisation"):
            block.append(src[i]); i += 1
        block.append(src[i]); i += 1
    else:
        i += 1
code = "\n".join(block)
assert "NAMES = dict(" in code and "--language" in code, "normalisation block not found in bin/vidscribe"

WHISPER = "mlx-community/whisper-large-v3-turbo-asr-fp16"
QWEN = "mlx-community/Qwen3-ASR-1.7B-8bit"

def run(argv):
    """Run the extracted block with the given argv; return (argv, stderr, exit_code)."""
    err = io.StringIO()
    old_argv, old_stderr = sys.argv, sys.stderr
    sys.argv, sys.stderr = list(argv), err
    try:
        exec(compile(code, "<vidscribe-language>", "exec"), {"sys": sys})
        return sys.argv, err.getvalue(), 0
    except SystemExit as e:
        return sys.argv, err.getvalue(), e.code
    finally:
        sys.argv, sys.stderr = old_argv, old_stderr

def lang_of(argv):
    return argv[argv.index("--language") + 1]

def check(name, argv, want_lang=None, want_exit=0, want_err=""):
    out_argv, err, code = run(argv)
    assert code == want_exit, f"{name}: exit {code}, want {want_exit} (stderr: {err!r})"
    assert want_err in err, f"{name}: stderr {err!r} lacks {want_err!r}"
    if want_lang is not None:
        assert lang_of(out_argv) == want_lang, f"{name}: language {lang_of(out_argv)!r}, want {want_lang!r}"
    print(f"ok: {name}")

# Whisper: a full name becomes its code (the issue's case).
check("whisper English -> en",
      ["vidscribe", "--model", WHISPER, "--language", "English"], "en")
check("whisper ENGLISH (case) -> en",
      ["vidscribe", "--model", WHISPER, "--language", "ENGLISH"], "en")
check("whisper code stays a code",
      ["vidscribe", "--model", WHISPER, "--language", "en"], "en")
check("whisper code outside the table passes through",
      ["vidscribe", "--model", WHISPER, "--language", "uk"], "uk")
# Whisper: an unknown name is refused, with a clear error, instead of being silently ignored.
check("whisper unknown name exits 1",
      ["vidscribe", "--model", WHISPER, "--language", "Ukrainian"],
      want_exit=1, want_err="unknown language 'Ukrainian'")
# Qwen3-ASR wants full names: the normalisation leaves it alone either way.
check("qwen3 full name untouched",
      ["vidscribe", "--model", QWEN, "--language", "English"], "English")
check("qwen3 code untouched (mapped to a name later)",
      ["vidscribe", "--model", QWEN, "--language", "en"], "en")
# No -l at all: nothing happens.
out_argv, err, code = run(["vidscribe", "--model", WHISPER])
assert code == 0 and "--language" not in out_argv
print("ok: no --language is a no-op")
print("all language-names checks passed")
PY
