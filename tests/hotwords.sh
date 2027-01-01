#!/usr/bin/env bash
# Runs bin/vidscribe's check for a hotword list written over noise on hand-made text.
set -euo pipefail
cli="$(cd "$(dirname "$0")/.." && pwd)/bin/vidscribe"
PYTHONOPTIMIZE= python3 - "$cli" <<'PY'
import re, sys
src = open(sys.argv[1], encoding="utf-8").read()
ns = {"re": re}
exec(src[src.index("def echo("):src.index("def pieces(")], ns)
names = "Parakeet, Letta, Qwen, Supabase, Vercel"
for name, text, hotwords, want in [
    ("whole list", "Parakeet, Letta, Qwen, Supabase, Vercel.", names, True),
    ("cut off inside a name", "Parakeet, Letta, Qwen, Supabase, Ver", names, True),
    ("three names", "Parakeet, Letta, Qwen.", names, False),
    ("list, then speech", "Parakeet, Letta, Qwen, Supabase, and Vercel are down", names, False),
    ("one Hindi name", "प्रियंका", "प्रियंका, दिल्ली, मुंबई, पुणे", False),
    ("Hindi list and full stop", "प्रियंका, दिल्ली, मुंबई, पुणे।", "प्रियंका, दिल्ली, मुंबई, पुणे", True),
    ("Arabic commas", "أحمد، ليلى، عمر، سارة", "أحمد، ليلى، عمر، سارة", True),
    ("one long name", "Jean-Pierre O'Neill de Souza", "Jean-Pierre O'Neill de Souza, Letta, Qwen, Vercel", False),
    ("short list", "Letta, Qwen", "Letta, Qwen", False),
    ("no text", "", names, False),
    ("no hotwords", "Hello there", None, False),
]:
    assert ns["echo"](text, hotwords) == want, name
    print(f"ok: {name}")
PY
