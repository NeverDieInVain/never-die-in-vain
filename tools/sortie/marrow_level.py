# -*- coding: utf-8 -*-
"""BLACK MARROW's radio and briefing clips to one level (median of the 50 ms frames over -45 dB), through a soft limiter.
Safe to run again. CP and the briefer as their own lines elsewhere, HALBERD-1 as his in data/radio_lines_orbital.json."""
import glob, wave
import numpy as np


def load(f):
    w = wave.open(f); p = w.getparams(); x = np.frombuffer(w.readframes(p.nframes), "<i2").astype(float).reshape(-1, p.nchannels) / 32768
    w.close(); return p, x


def level(x, r):
    n = int(r * 0.05); m = x[:, 0]
    v = [10 * np.log10((m[i:i + n] ** 2).mean() + 1e-12) for i in range(0, len(m) - n, n)]
    return float(np.median([a for a in v if a > -45]))


def limit(x, top=0.89, knee=0.6):
    a = np.abs(x); over = a > knee
    y = x.copy(); y[over] = np.sign(x[over]) * (knee + (top - knee) * np.tanh((a[over] - knee) / (top - knee)))
    return y


hal = np.median([level(load(f)[1], load(f)[0].framerate) for f in glob.glob("audio/radio/st_od_1*.wav")])
for f in sorted(glob.glob("audio/radio/bm_*.wav") + glob.glob("audio/briefing/bm_b_*.wav")):
    p, x = load(f)
    want = -19.5 if "bm_b_" in f else hal if "bm_hb" in f else -18.5
    was = level(x, p.framerate); y = x
    if abs(want - was) > 1:
        g = want - was
        for _ in range(6):
            y = limit(x * 10 ** (g / 20)); d = want - level(y, p.framerate); g += d
            if abs(d) < 0.3: break
        w = wave.open(f, "wb"); w.setparams(p); w.writeframes((y * 32767).astype("<i2").tobytes()); w.close()
    print("%-34s %.1f -> %.1f peak %.2f, %.2f s" % (f.replace("\\", "/")[6:], was, level(y, p.framerate), np.abs(y).max(), len(y) / p.framerate))
