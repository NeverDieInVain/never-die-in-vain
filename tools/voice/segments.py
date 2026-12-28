"""Where the phrases of a spoken take start: the onsets after each pause (envelope below `floor_db`
under the take's loudest for at least `gap` s). For timing visuals to a speech (FIREFLIES' funeral:
a light on each coffin as Kuze names its pilot; the onsets go in data/pa_lines.json "marks").

  python tools/voice/segments.py <take.wav> [gap=0.32] [floor_db=-24]
"""
import sys

import numpy as np
from scipy.io import wavfile

path = sys.argv[1]
gap = float(sys.argv[2]) if len(sys.argv) > 2 else 0.32
floor_db = float(sys.argv[3]) if len(sys.argv) > 3 else -24.0
sr, x = wavfile.read(path)
x = x.astype(np.float64)
if x.ndim > 1:
    x = x.mean(axis=1)
hop = int(sr * 0.02)
env = np.array([np.sqrt(np.mean(x[i:i + hop] ** 2)) for i in range(0, len(x) - hop, hop)])
db = 20 * np.log10(env / (env.max() + 1e-9) + 1e-9)
loud = db > floor_db
onsets = []
quiet = gap  # (the start counts as after a pause)
for i, on in enumerate(loud):
    t = i * hop / sr
    if on:
        if quiet >= gap:
            onsets.append(round(t, 2))
        quiet = 0.0
    else:
        quiet += hop / sr
print(len(onsets), onsets)
