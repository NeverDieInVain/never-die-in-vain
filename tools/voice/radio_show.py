"""Beta Late Than Never: build a talk-radio segment from its script (voice/radio/beta_late/segNN.json).
    python tools/voice/radio_show.py lines <seg.json>                  writes <seg dir>/<seg>_takes.json for record.mjs
    node tools/trailer/record.mjs <takes.json> <seg dir>/<seg>_takes   one continuous take per speaker
    node tools/trailer/scream_stt.mjs <seg dir>/<seg>_takes            word timestamps
    python tools/voice/radio_show.py build <seg.json>                  splits the takes, writes <seg>_lines/ and <seg>.wav
The split finds each line's words in the speaker's take by aligning the script with the speech-to-text. Callers go through
a telephone band and sit 3 dB under the host. A line whose text ends without punctuation is cut off by the next speaker."""
import difflib
import json
import os
import re
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SR = 24000
mode, seg = sys.argv[1:3]
DATA = json.load(open(seg, encoding="utf8"))
base = os.path.splitext(seg)[0]
takes = base + "_takes"


def words(s):
    return re.findall(r"[a-z0-9']+", s.lower().replace("-", " "))


if mode == "lines":
    out = []
    for sp, cfg in DATA["speakers"].items():
        say = "\n\n".join(t if t[-1] in ".?!'" else t + "..." for s, t in DATA["lines"] if s == sp)
        out.append({"id": sp, "who": sp, "voice": cfg["voice"], "chain": "clean", "lang": "en",
                    "settings": {"stability": cfg["stability"], "similarity_boost": cfg["similarity"]},
                    "tags": cfg["tags"], "say": say, "ja": say})
    json.dump({"voices": {}, "lines": out}, open(base + "_takes.json", "w", encoding="utf8"), ensure_ascii=False, indent=1)
    sys.exit(0)


def phone(x):
    y = sosfilt(butter(3, [320, 3200], "bandpass", fs=SR, output="sos"), x)
    y = np.tanh(y * 3.0) / 3.0
    return y / (np.abs(y).max() or 1)


def tape(x):
    """A cheap home cassette played on air: wobbling speed, a narrow band, a small room, hiss."""
    t = np.arange(len(x)) / SR
    warp = t + 0.0022 * np.sin(2 * np.pi * 0.9 * t) + 0.0006 * np.sin(2 * np.pi * 7.3 * t)
    y = np.interp(warp, t, x)
    room = np.zeros(int(SR * 0.09))
    room[[0, int(SR * 0.021), int(SR * 0.047), int(SR * 0.083)]] = [1.0, 0.34, 0.22, 0.12]
    y = np.convolve(y, room)[:len(y)]
    y = sosfilt(butter(2, [180, 4600], "bandpass", fs=SR, output="sos"), y)
    y = np.tanh(y * 2.0) / 2.0
    y = y / (np.abs(y).max() or 1)
    noise = sosfilt(butter(2, [1500, 8000], "bandpass", fs=SR, output="sos"), np.random.default_rng(1998).standard_normal(len(y)))
    return y + noise / np.sqrt(np.mean(noise * noise)) * 10 ** (-38 / 20)


def treat(cfg, x):
    return tape(x) if cfg.get("tape") else (phone(x) if cfg["phone"] else x)


def rms_db(x):
    return 20 * np.log10(np.sqrt(np.mean(x * x)) + 1e-9)


pieces = {}
for sp in DATA["speakers"]:
    sr, a = wavfile.read(os.path.join(takes, sp + ".wav"))
    assert sr == SR
    a = a.astype(np.float64) / 32768
    stt = [w for w in json.load(open(os.path.join(takes, sp + ".stt.json"), encoding="utf8"))["words"] if w["type"] == "word"]
    heard = []
    owner = []
    for i, w in enumerate(stt):
        for t in words(w["text"]):
            heard.append(t)
            owner.append(i)
    script, line_of = [], []
    mine = [k for k, (s, _) in enumerate(DATA["lines"]) if s == sp]
    for k in mine:
        for t in words(DATA["lines"][k][1]):
            script.append(t)
            line_of.append(k)
    match = difflib.SequenceMatcher(None, script, heard, autojunk=False)
    hits = {}
    for b in match.get_matching_blocks():
        for j in range(b.size):
            hits.setdefault(line_of[b.a + j], []).append(owner[b.b + j])
    # a word the transcript heard differently ("Beater") still belongs to its line: a line runs up to the next line's first word
    firsts = [min(hits[k]) for k in mine]
    firsts[0] = 0  # the same at the very start of the take ("Mae, they're chickens")
    bounds = {}
    for n, k in enumerate(mine):
        last = firsts[n + 1] - 1 if n + 1 < len(mine) else len(stt) - 1
        bounds[k] = (stt[firsts[n]]["start"], stt[last]["end"])
        said = " ".join(w["text"] for w in stt[firsts[n]:last + 1])
        if words(said) != words(DATA["lines"][k][1]):
            print(f"HEARD {k + 1:02d} {sp}: {said}")
    for n, k in enumerate(mine):
        s, e = bounds[k]
        # the pause to the neighbours decides how much breath and tail each piece keeps
        prev_end = bounds[mine[n - 1]][1] if n else 0.0
        next_start = bounds[mine[n + 1]][0] if n + 1 < len(mine) else len(a) / SR
        s = max(s - 0.06, (prev_end + s) / 2)
        e = min(e + 0.15, (e + next_start) / 2)
        x = a[int(s * SR):int(e * SR)].copy()
        # no dead air inside a piece: 40 ms before the first sound, 120 ms after the last
        env = np.convolve(np.abs(x), np.ones(240) / 240, "same")
        on = np.nonzero(env > env.max() * 10 ** (-40 / 20))[0]
        x = x[max(0, on[0] - int(0.04 * SR)):on[-1] + int(0.12 * SR)]
        fade = int(0.012 * SR)
        x[:fade] *= np.linspace(0, 1, fade)
        x[-fade:] *= np.linspace(1, 0, fade)
        pieces[k] = x

# one level per speaker, set over the whole take, so the read stays one performance
out_dir = base + "_lines"
os.makedirs(out_dir, exist_ok=True)
levels = {}
for sp, cfg in DATA["speakers"].items():
    joined = np.concatenate([pieces[k] for k, (s, _) in enumerate(DATA["lines"]) if s == sp])
    joined = treat(cfg, joined)
    levels[sp] = (-20.0 if not cfg["phone"] and not cfg.get("tape") else -23.0) - rms_db(joined)


def dialtone():
    """The line drops: a receiver click, then two seconds of a US dial tone that May talks over."""
    t = np.arange(int(SR * 1.8)) / SR
    tone = (np.sin(2 * np.pi * 350 * t) + np.sin(2 * np.pi * 440 * t)) / 2
    tone[:int(SR * 0.12)] = 0
    tone[int(SR * 0.05):int(SR * 0.058)] = 0.8
    fade = int(SR * 0.05)
    tone[-fade:] *= np.linspace(1, 0, fade)
    return phone(tone) * 10 ** (-26 / 20)


def whistle():
    """A warden's pea whistle blown right into a telephone: the mouthpiece and the line give up, hard clipped and crackling."""
    t = np.arange(int(SR * 1.2)) / SR
    y = np.sin(2 * np.pi * 2750 * t + 4.0 * np.sin(2 * np.pi * 38 * t)) * (0.65 + 0.35 * np.sign(np.sin(2 * np.pi * 38 * t)))
    y += 0.35 * np.random.default_rng(38).standard_normal(len(t))
    fade = int(SR * 0.012)
    y[:fade] *= np.linspace(0, 1, fade)
    y[-fade * 4:] *= np.linspace(1, 0, fade * 4)
    y = sosfilt(butter(3, [320, 3200], "bandpass", fs=SR, output="sos"), y)
    y = np.clip(y * 30.0, -1, 1)
    return y * 10 ** (-16 / 20)


def click():
    """Someone lifts the extension: a pop, then a moment of the line dropping."""
    n = int(SR * 0.16)
    y = np.random.default_rng(7).standard_normal(n) * np.exp(-np.arange(n) / (SR * 0.006))
    return phone(y) * 10 ** (-18 / 20)


FX = {"whistle": whistle, "click": click, "dialtone": dialtone}


mix = []
for k, (sp, text) in enumerate(DATA["lines"]):
    if sp == "FX":
        mix.append(FX[text]())
        continue
    x = pieces[k]
    x = treat(DATA["speakers"][sp], x)
    x = np.clip(x * 10 ** (levels[sp] / 20), -0.97, 0.97)
    wavfile.write(os.path.join(out_dir, f"{k + 1:02d}_{sp}.wav"), SR, (x * 32767).astype(np.int16))
    cut_off = k > 0 and DATA["lines"][k - 1][0] != "FX" and DATA["lines"][k - 1][1][-1] not in ".?!'"
    mix.append(np.zeros(int(SR * (0.0 if cut_off else 0.32))))
    mix.append(x)
y = np.concatenate(mix + [np.zeros(int(SR * 0.3))])
wavfile.write(base + ".wav", SR, (np.clip(y, -0.97, 0.97) * 32767).astype(np.int16))
print(f"{len(DATA['lines'])} lines, {len(y) / SR:.1f} s, " + ", ".join(f"{s} {levels[s]:+.1f} dB" for s in levels))
for k, (sp, text) in enumerate(DATA["lines"]):
    if sp != "FX":
        print(f"{k + 1:02d} {sp:8s} {len(pieces[k]) / SR:5.2f} s  {rms_db(pieces[k]):6.1f} dB  {text[:48]}")
