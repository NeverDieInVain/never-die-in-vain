"""Flags carrier-cut clips whose first word was clipped: a clip cut in the middle of a word starts loud.
Measures the RMS of the first 12 ms (after the radio chain's 25 ms bed) against the clip's speech level.
  python tools/voice/onset_check.py <voice> <prefix> [threshold]     e.g. kurea namec_ 0.25
Prints the suspects as voice:clip (for pilotgen.mjs record --redo).
"""
import os
import sys
import wave

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def onset(path):
    w = wave.open(path)
    x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32768
    sr = w.getframerate()
    a = int(sr * 0.025)  # voxPart's pre-roll of bed
    n = int(sr * 0.012)
    head = np.sqrt(np.mean(x[a:a + n] ** 2))
    fr = int(sr * 0.02)
    lv = [np.sqrt(np.mean(x[i:i + fr] ** 2)) for i in range(0, len(x) - fr, fr)]
    return head / (np.percentile(lv, 90) + 1e-9)


voice, pre = sys.argv[1], sys.argv[2]
th = float(sys.argv[3]) if len(sys.argv) > 3 else 0.25
d = os.path.join(ROOT, 'sound-inbox', 'pilotgen', voice)
bad = []
for f in sorted(os.listdir(d)):
    if f.startswith(pre) and f.endswith('.wav'):
        r = onset(os.path.join(d, f))
        if r > th:
            bad.append((r, f[:-4]))
for r, f in sorted(bad, reverse=True):
    print(f'{r:.2f} {voice}:{f}')
print('REDO ' + ','.join(f'{voice}:{f}' for _, f in bad))
