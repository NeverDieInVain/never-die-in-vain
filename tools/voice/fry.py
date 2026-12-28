"""Vocal fry gauge for a female voice (2026-11-07 radio host): how much of the voiced time creaks.
    python tools/voice/fry.py <take.wav> [...]
40 ms frames, 10 ms hop. A frame counts as voiced when it is within 30 dB of the take's loudest frames and its energy
sits below 1.5 kHz (sibilants are out). It creaks when its pitch falls below 120 Hz, or when it has no clear pitch at all.
Prints creak % of voiced time, the same for each sentence end (the last 300 ms before a pause, where fry gathers) and the
median pitch. A comparison between takes of one voice, not an absolute measure."""
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt


def frames(x, sr):
    n, hop = int(sr * 0.04), int(sr * 0.01)
    return [x[i:i + n] for i in range(0, len(x) - n, hop)]


def analyse(path):
    sr, x = wavfile.read(path)
    x = x.astype(np.float64) / (np.abs(x).max() or 1)
    low = sosfilt(butter(4, 1500, "low", fs=sr, output="sos"), x)
    fr, lf = frames(x, sr), frames(low, sr)
    rms = np.array([np.sqrt(np.mean(f * f)) for f in fr])
    low_rms = np.array([np.sqrt(np.mean(f * f)) for f in lf])
    top = np.percentile(rms, 95)
    voiced = (rms > top * 10 ** (-30 / 20)) & (low_rms > rms * 0.5)
    lo, hi = int(sr / 400), int(sr / 50)
    f0 = np.zeros(len(fr))
    clear = np.zeros(len(fr), bool)
    for i, f in enumerate(lf):
        if not voiced[i]:
            continue
        g = f - f.mean()
        ac = np.correlate(g, g, "full")[len(g) - 1:]
        if ac[0] <= 0:
            continue
        ac = ac / ac[0]
        k = lo + int(np.argmax(ac[lo:hi]))
        # the strongest peak can be a multiple of the true period: take the shortest lag nearly as strong
        for d in (4, 3, 2):
            s = k // d
            w = ac[max(lo, s - 3):s + 4]
            if len(w) and w.max() >= ac[k] * 0.85:
                k = max(lo, s - 3) + int(np.argmax(w))
                break
        f0[i] = sr / k
        clear[i] = ac[k] > 0.45
    creak = voiced & (~clear | (f0 < 120))
    pct = 100 * creak.sum() / max(1, voiced.sum())
    # sentence ends: voiced frames in the last 300 ms before 150+ ms of silence
    ends = np.zeros(len(fr), bool)
    i = 0
    while i < len(fr):
        if voiced[i]:
            i += 1
            continue
        j = i
        while j < len(fr) and not voiced[j]:
            j += 1
        if j - i >= 15 and i > 0:
            ends[max(0, i - 30):i] = True
        i = j
    end_pct = 100 * (creak & ends).sum() / max(1, (voiced & ends).sum())
    return pct, end_pct, np.median(f0[clear & (f0 >= 120)]) if (clear & (f0 >= 120)).any() else 0


for p in sys.argv[1:]:
    a, b, c = analyse(p)
    print(f"creak {a:5.1f}%  ends {b:5.1f}%  pitch {c:4.0f} Hz  {p.replace(chr(92), '/').split('/')[-1]}")
