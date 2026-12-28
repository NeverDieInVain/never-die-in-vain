"""Chomp a take's final drawn-out scream (the Developer 2026-11-19: "cut off any NOOO ... clipped halfway off like
someone got chomped would be better"; the long scream itself can be a generic sound effect). Finds the last voiced
run after a pause (>= --gap s of near-silence) and cuts it --keep s in (default 0: the whole scream goes, the line ends on the words before it; a 6 ms fade).
    python tools/voice/chomp.py <wav> [<wav>...] [--keep 0.3] [--gap 0.2]"""
import sys
import numpy as np
from scipy.io import wavfile

args = sys.argv[1:]
def opt(f, d):
    if f in args:
        i = args.index(f); v = float(args[i + 1]); del args[i:i + 2]; return v
    return d
KEEP = opt('--keep', 0.0)  # (the Developer 2026-11-19: "clip the NOO entirely": the general rule, keep nothing of it)
GAP = opt('--gap', 0.2)
for f in args:
    sr, x = wavfile.read(f)
    h = int(sr * 0.02)
    e = np.array([np.sqrt(np.mean((x[i:i + h].astype(float) / 32768) ** 2)) for i in range(0, len(x) - h, h)])
    on = e > 0.02
    v = np.nonzero(on)[0]
    last = v[-1]
    start = last
    quiet = 0
    while start > 0:  # back from the end to the pause before the last run
        if on[start - 1]:
            quiet = 0
        else:
            quiet += 1
            if quiet * 0.02 >= GAP:
                break
        start -= 1
    start += quiet  # (first voiced frame of the run)
    cut = min(len(x), int((start * 0.02 + KEEP) * sr))
    y = x[:cut].astype(float)
    n = int(sr * 0.006)
    y[-n:] *= np.linspace(1, 0, n)
    wavfile.write(f, sr, y.astype(np.int16))
    print(f'{f}: last run at {start * 0.02:.2f} s, cut at {cut / sr:.2f} s (was {len(x) / sr:.2f})')
