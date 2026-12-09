#!/usr/bin/env bash
# Runs bin/vidscribe's Cohere cue builder on hand-made word times.
set -euo pipefail
cli="$(cd "$(dirname "$0")/.." && pwd)/bin/vidscribe"
PYTHONOPTIMIZE= python3 - "$cli" <<'PY'
import sys, textwrap
src = open(sys.argv[1], encoding="utf-8").read()
code = src[src.index("    def cues("):src.index("    def cohere_generate")]
ns = {}
exec(textwrap.dedent(code), ns)
cues = ns["cues"]

def words(*spec):  # (word, start, end)
    return [dict(word=w, start=s, end=e) for w, s, e in spec]

def check(name, got, want):
    got = [(c["start"], c["end"], c["text"]) for c in got]
    assert got == want, f"{name}: got {got}, want {want}"
    print(f"ok: {name}")

# sentence end inside the word ("weapon.") cuts the cue; times are absolute (second piece at 35 s)
check("english", cues("A weapon. There ought", words(("A", 35.0, 35.2), ("weapon.", 35.2, 35.8),
      ("There", 36.0, 36.3), ("ought", 36.3, 36.6)), 35, 70),
      [(35.0, 35.8, "A weapon."), (36.0, 36.6, "There ought")])
# the aligner drops 频 and punctuation; the cue text keeps both
check("chinese", cues("拍视频。好", words(("拍", 1, 1.2), ("视", 1.2, 1.4), ("好", 2, 2.2)), 0, 35),
      [(1, 1.4, "拍视频。"), (2, 2.2, "好")])
# an opening ¿ stays with its question
check("spanish", cues("Hola. ¿Qué tal?", words(("Hola", 0, 0.5), ("Qué", 0.6, 0.8), ("tal", 0.8, 1.0)), 0, 35),
      [(0, 0.5, "Hola."), (0.6, 1.0, "¿Qué tal?")])
# Arabic question mark
check("arabic", cues("كيف حالك؟ أنا بخير", words(("كيف", 0, 0.3), ("حالك", 0.3, 0.7), ("أنا", 0.8, 1), ("بخير", 1, 1.3)), 0, 35),
      [(0, 0.7, "كيف حالك؟"), (0.8, 1.3, "أنا بخير")])
# when matching stops, the unmatched rest runs to the piece's end
gap = "x" * 40
check("unmatched rest", cues(f"one {gap} three four", words(("one", 0, 0.5), ("three", 5, 5.5), ("four", 5.5, 6)), 0, 35),
      [(0, 35, f"one {gap} three four")])
# a straight quote can close a sentence, so it stays where it is
check("closing quote", cues('他说"好。"然后', words(("他", 0, 0.2), ("说", 0.2, 0.4), ("好", 0.5, 0.7),
      ("然", 1, 1.2), ("后", 1.2, 1.4)), 0, 35), [(0, 0.7, '他说"好。"'), (1, 1.4, "然后")])
# no aligned words: one cue for the piece
check("fallback", cues("hm", [], 3, 7), [(3, 7, "hm")])
PY
