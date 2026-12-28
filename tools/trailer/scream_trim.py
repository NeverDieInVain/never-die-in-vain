"""Trailer v12 drop scream QC, step 2 (docs/trailer_plan_v12.md): the takes the speech-to-text read as exactly
"all units, open fire" after at most a warm-up yell (eleven_v3 often screams an "Ah!" before the line, as it grunted
before the Japanese one in v4): the warm-up cut off at the quiet break before "All" (6 ms fade-in), nothing else
touched; then the shape, from a 10 ms envelope (dB re the take's loudest 10 ms):
  words   "all units, open" (from the first word to the start of "fire") and its mean level
  fire    the held "fiiire": the last stretch within 10 dB of the peak, its length and mean level
  lead    fire level - words level (the order must already be yelled, not spoken then screamed)
  tail    the voice's end (-40 dB) after the fire's onset
Out: a laugh / growl event tag, a missing / extra word, no quiet break before "All" to cut at (under -24 dB),
words over 2.4 s (slow), a fire hold under 0.4 s, a lead over 8 dB (spoken then screamed).
    python tools/trailer/scream_trim.py <takes_dir> <out_dir> [--ja]
--ja: the Japanese line (全機、撃てぇーっ！ or 全機、射撃開始ーっ！): the speech-to-text must read as one of them from some
word on (the held vowel and its stop ignored); "words" is then the line up to the held vowel.
Writes <out_dir>/<take>.wav for every take kept and prints one line per take (KEEP or the reason)."""
import json
import os
import re
import sys

import numpy as np
from scipy.io import wavfile

JA = "--ja" in sys.argv  # v12 (the Developer: every radio line is Japanese): 全機、撃てぇぇーっ！ / 全機、射撃開始ーっ！
src, out = [a for a in sys.argv[1:] if not a.startswith("--")][:2]
os.makedirs(out, exist_ok=True)
WANT = ["all", "units", "open", "fire"]
JA_OK = re.compile(r"^(全機|ぜんき|前期|全期|ゼンキ)(撃て|うて|打て|討て|ウテ|射撃開始|しゃげきかいし|射撃かいし)$")
# (--ja-loose: the speech-to-text can't spell a screamed 全機: it reads チェンジ, 天智, 電気, 全治, 全球... So the verb
# must be right (撃て / 打て, or something-開始) after a 1-4 character stand-in for 全機 that isn't a warm-up yell;
# Gemini's listen then checks the words.)
JA_LOOSE = re.compile(r"^(?![あぁうわァアー])(.{1,4})(撃て|打て|討て|うて|ウテ|.{2,4}開始)$")
if "--ja-loose" in sys.argv:
    JA, JA_OK = True, JA_LOOSE
sys.stdout.reconfigure(encoding="utf-8")
# (--break-db=<dB>: how quiet the break before the line must be to cut a warm-up yell off there (default -24); a
# shallower break gets a 25 ms fade-in instead of 6 ms)
BREAK_DB = next((float(a.split("=")[1]) for a in sys.argv if a.startswith("--break-db=")), -24.0)


def ja_norm(s):
    s = re.sub(r"[\s、。，．,.!！?？~〜ー―‐\-…・「」]", "", s)
    s = re.sub(r"[ぇェえエぁァっッ]+$", "", s)  # (the held vowel and its stop)
    return re.sub(r"[ぇェぁァっッ]", "", s)


def ja_start(words):
    """The first word token from which the rest reads as the line (a warm-up yell before it is cut off), or -1."""
    texts = [t["text"] for t in words]
    for k in range(len(texts)):
        if JA_OK.match(ja_norm("".join(texts[k:]))):
            return k
    return -1


def norm(w):
    w = re.sub(r"[^a-z]", "", w.lower())
    w = re.sub(r"(.)\1{2,}", r"\1\1", w)
    return "fire" if re.fullmatch(r"fi+r+e*|fi+e*r+", w) else w


def env(x, sr):
    hop = sr // 100
    n = len(x) // hop
    r = np.sqrt((x[:n * hop].reshape(n, hop) ** 2).mean(1)) + 1e-9
    return r, 20 * np.log10(r / r.max())


rows = []
for f in sorted(os.listdir(src)):
    if not f.endswith(".wav"):
        continue
    sttf = os.path.join(src, f[:-4] + ".stt.json")
    if not os.path.exists(sttf):
        continue
    j = json.load(open(sttf, encoding="utf8"))
    toks = j.get("words", [])
    ev = [t["text"] for t in toks if t.get("type") == "audio_event"]
    words = [t for t in toks if t.get("type") == "word"]
    nw = [norm(t["text"]) for t in words]
    why = ""
    if any(re.search(r"laugh|growl|chuckl|sigh|pant", e, re.I) for e in ev):
        why = "EVENT %s" % ",".join(ev)
    if JA:
        k = ja_start(words)
    else:
        try:
            k = nw.index("all")
        except ValueError:
            k = -1
    if not why and (k < 0 or (not JA and nw[k:] != WANT)):
        why = "WORDS %r" % j.get("text")
    sr, x = wavfile.read(os.path.join(src, f))
    x = x.astype(np.float32) / 32768 if x.dtype == np.int16 else x.astype(np.float32)
    if x.ndim > 1:
        x = x.mean(1)
    cut = 0.0
    if not why and k > 0:
        a = float(words[k]["start"])
        b = float(words[k - 1]["end"])
        for t in toks:  # (an event tag's span counts as voice too)
            if t.get("type") == "audio_event" and float(t["end"]) <= a + 0.01:
                b = max(b, float(t["end"]))
        r, db = env(x, sr)
        lo, hi = int(max(b - 0.1, 0) * 100), int(a * 100) + 1
        if hi <= lo:
            lo = max(hi - 15, 0)
        i = lo + int(np.argmin(db[lo:hi]))
        if db[i] > BREAK_DB:
            why = "NO-BREAK (%.0f dB before the line)" % db[i]
        else:
            cut = i / 100.0
    if not why and k == 0:
        a = float(words[0]["start"])
        r, db = env(x, sr)
        i = int(np.argmin(db[: int(a * 100) + 1])) if a > 0.02 else 0
        cut = i / 100.0
    if why:
        rows.append((f, "OUT  " + why))
        continue
    y = x[int(cut * sr):].copy()
    fi = int((0.006 if cut == 0.0 or BREAK_DB <= -24 else 0.025) * sr)
    y[:fi] *= np.linspace(0, 1, fi)
    r, db = env(y, sr)
    voiced = np.where(db > -30)[0]
    a0, e = voiced[0], voiced[-1]
    loud = db > -10
    h = e
    while h > a0 and not loud[h]:
        h -= 1
    end_h, miss = h, 0
    while h > a0:
        if loud[h - 1]:
            miss = 0
        else:
            miss += 1
            if miss > 6:
                h += miss - 1
                break
        h -= 1
    fire_db = 20 * np.log10(np.sqrt((r[h:end_h + 1] ** 2).mean()) / r.max())
    w = r[a0:h][db[a0:h] > -30]
    words_db = 20 * np.log10(np.sqrt((w ** 2).mean()) / r.max()) if len(w) else -99.0
    dead = np.where(db > -40)[0][-1]
    m = dict(words=(h - a0) / 100.0, fire=(end_h - h + 1) / 100.0, fire_db=fire_db, words_db=words_db,
             lead=fire_db - words_db, onset=h / 100.0, tail=(dead - h + 1) / 100.0, length=len(y) / sr, cut=cut)
    why = ("SLOW %.2f" % m["words"] if m["words"] > 2.4 else "SHORT-FIRE %.2f" % m["fire"] if m["fire"] < 0.4 else
           "SPOKEN-LEAD %.1f" % m["lead"] if m["lead"] > 8 else "")
    stats = "cut %.2f  words %.2f s %5.1f dB  fire %.2f s %5.1f dB (onset %.2f)  lead %4.1f  tail %.2f  len %.2f" % (
        m["cut"], m["words"], m["words_db"], m["fire"], m["fire_db"], m["onset"], m["lead"], m["tail"], m["length"])
    if why:
        rows.append((f, "OUT  %s  %s" % (why, stats)))
        continue
    wavfile.write(os.path.join(out, f), sr, (np.clip(y, -1, 1) * 32767).astype(np.int16))
    rows.append((f, "KEEP %s" % stats))
for f, s in rows:
    print("%-26s %s" % (f, s))
print(sum(1 for _, s in rows if s.startswith("KEEP")), "kept of", len(rows))
