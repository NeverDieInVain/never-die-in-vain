"""Stilted-voice QA (the Developer 2026-10-25 #8: "this 2 word at a time voice acting problem ... 'I TALK, like this,
very stilted, not sure, why'"). Two checks, both a FAIL in the QA sweep (tools/qa_sweep.py audit_voice_gaps):

1. CHOPPY-SAY: a line's TTS text ("say", the kana reading ElevenLabs is given) with pauses its own script ("ja")
   hasn't. The cause of #8: kana readings written with a comma after nearly every word ("こうげきたい、しんにゅう、
   たにごと、やきはらう"); eleven_v3 breaks and resets its intonation at every comma, and lines.mjs's max_gap squeeze
   then packs the fragments tight: two words, a gap, two words. A "say" may add at most one comma the "ja" hasn't
   ([tags] ignored). Every data/*.json dict with "say" and "ja" (radio lines, the pilot pool, briefings, PA).
2. GAP: a radio clip (audio/radio/*.wav, audio/radio/body/*.wav) with an internal silence longer than --max-gap
   seconds (default 1.5): a take whose own pacing stalls mid-line. The envelope in 10 ms frames, silence = 20 dB
   under the clip's loud level (its 95th percentile: the radio hiss sits ~30 dB under the voice), blips under
   80 ms ignored (the radio chain's key-up and release clicks), only between the first and last speech. A line
   whose script pauses on purpose ("…", "...", "——", "―") or that has "gap_ok": true is not checked.

  python tools/voice/gap_check.py [--max-gap 1.5] [--text-only | --audio-only] [--all]
Prints CHOPPY-SAY / GAP lines (--all: every clip's longest gap) and a summary; exit code 1 if any.
"""
import glob
import json
import os
import re
import sys
import wave

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
COMMA = "、,，"
TAG = re.compile(r"\[[^\]]*\]")
PAUSE_OK = re.compile(r"…|\.\.\.|——|―|ーー")


def _commas(s):
    t = TAG.sub("", s)
    return sum(t.count(c) for c in COMMA)


def say_lint():
    """[(file, path, extra commas, say)] for every say that adds 2+ pauses its ja hasn't."""
    out = []

    def walk(o, f, path):
        if isinstance(o, dict):
            if isinstance(o.get("say"), str) and isinstance(o.get("ja"), str):
                n = _commas(o["say"]) - _commas(o["ja"])
                if n >= 2:
                    out.append((f, path, n, o["say"]))
            for k, v in o.items():
                walk(v, f, path + "/" + str(k))
        elif isinstance(o, list):
            for i, v in enumerate(o):
                walk(v, f, "%s/%d" % (path, i))

    for f in sorted(glob.glob(os.path.join(ROOT, "data", "*.json"))):
        try:
            d = json.load(open(f, encoding="utf-8"))
        except (OSError, ValueError):
            continue
        walk(d, os.path.relpath(f, ROOT).replace("\\", "/"), "")
    return out


def max_gap(path, rel_db=-20.0):
    """The longest silence (s) between a clip's first and last speech, or None (not 16-bit / too short)."""
    import numpy as np
    w = wave.open(path)
    if w.getsampwidth() != 2:
        return None
    sr, ch, n = w.getframerate(), w.getnchannels(), w.getnframes()
    a = np.frombuffer(w.readframes(n), np.int16).astype(np.float32) / 32768.0
    if ch > 1:
        a = a.reshape(-1, ch).mean(1)
    f = int(sr * 0.01)
    m = len(a) // f
    if m < 20:
        return None
    db = 20.0 * np.log10(np.sqrt((a[:m * f].reshape(m, f) ** 2).mean(1)) + 1e-9)
    on = (db > np.percentile(db, 95) + rel_db).astype(np.int8)
    # runs of speech: [start, end) from the edges of the padded mask
    e = np.diff(np.concatenate(([0], on, [0])))
    st, en = np.nonzero(e == 1)[0], np.nonzero(e == -1)[0]
    keep = (en - st) >= 8  # (blips under 80 ms: the radio chain's key-up and release clicks)
    st, en = st[keep], en[keep]
    if len(st) < 2:
        return 0.0 if len(st) else None
    return float((st[1:] - en[:-1]).max()) * 0.01


def _lines():
    L = {}
    for f in glob.glob(os.path.join(ROOT, "data", "radio_lines*.json")):
        d = json.load(open(f, encoding="utf-8"))
        for k, v in (d.get("lines", {}) if isinstance(d, dict) else {}).items():
            if isinstance(v, dict):
                L[k] = v
    return L


def audio_gaps(limit=1.5, every=False):
    """[(clip, gap s, id)] over the limit (every: all clips with a known line)."""
    L = _lines()
    out = []
    files = glob.glob(os.path.join(ROOT, "audio", "radio", "*.wav")) + glob.glob(os.path.join(ROOT, "audio", "radio", "body", "*.wav"))
    for p in sorted(files):
        b = os.path.basename(p)[:-4]
        while b and b not in L and "_" in b:
            b = b.rsplit("_", 1)[0]  # (<id>_<voice>: the player's own takes)
        l = L.get(b)
        if l is None or l.get("gap_ok"):
            continue
        if PAUSE_OK.search(str(l.get("say", "")) + str(l.get("ja", ""))):
            continue
        try:
            g = max_gap(p)
        except (OSError, EOFError, wave.Error):
            continue
        if g is not None and (every or g > limit):
            out.append((os.path.relpath(p, ROOT).replace("\\", "/"), g, b))
    return out


def report(limit=1.5, text=True, audio=True, every=False):
    lines = []
    bad = 0
    if text:
        s = say_lint()
        bad += len(s)
        for f, path, n, say in s:
            lines.append("CHOPPY-SAY %s %s: the say adds %d pauses the ja hasn't: %s" % (f, path, n, say[:80]))
        lines.insert(0, "AUDIT say texts: %d with pauses their script hasn't" % len(s))
    if audio:
        g = audio_gaps(limit, every)
        over = [x for x in g if x[1] > limit]
        bad += len(over)
        lines.append("AUDIT radio clips: %d with an internal silence over %.1f s" % (len(over), limit))
        for clip, gap, lid in sorted(g, key=lambda x: -x[1]):
            lines.append("%s %s %.2f s (line %s)" % ("GAP" if gap > limit else "gap", clip, gap, lid))
    return "\n".join(lines) + "\n", bad


if __name__ == "__main__":
    a = sys.argv[1:]
    lim = float(a[a.index("--max-gap") + 1]) if "--max-gap" in a else 1.5
    txt, bad = report(lim, "--audio-only" not in a, "--text-only" not in a, "--all" in a)
    sys.stdout.buffer.write(txt.encode("utf-8"))
    sys.exit(1 if bad else 0)
