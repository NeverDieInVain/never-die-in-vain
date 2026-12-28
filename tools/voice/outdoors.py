"""A voice shouted in the open, a little way off (no mic): FIREFLIES' funeral sergeant (st_fu_kamae,
st_fu_ute1-3). Takes the dry take, rolls off the top a touch (distance), adds the slap of the hangar
walls and a short outdoor tail, and levels it. The mix (quieter than the PA) is scripts/funeral.gd's.

  python tools/voice/outdoors.py <in.wav> <out.wav>      (numpy + scipy)
"""
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, lfilter

src, dst = sys.argv[1], sys.argv[2]
sr, x = wavfile.read(src)
x = x.astype(np.float64) / 32768.0
if x.ndim > 1:
    x = x.mean(axis=1)
pad = np.concatenate([x, np.zeros(int(sr * 1.6))])
b, a = butter(2, 5200 / (sr / 2))
near = lfilter(b, a, pad)
wet = np.zeros_like(pad)
for d_ms, g in [(37, 0.32), (53, 0.26), (71, 0.2), (190, 0.22), (320, 0.12)]:  # the ground, the coffins' stands, the hangars
    d = int(sr * d_ms / 1000)
    wet[d:] += near[: len(near) - d] * g
for d_ms, g in [(29.7, 0.72), (37.1, 0.7), (41.1, 0.69), (43.7, 0.68)]:  # a short open-air tail
    d = int(sr * d_ms / 1000)
    aa = np.zeros(d + 1)
    aa[0] = 1.0
    aa[d] = -g
    wet += lfilter([1.0], aa, near) * 0.06
b2, a2 = butter(1, 2800 / (sr / 2))
wet = lfilter(b2, a2, wet)
out = near + wet * 0.8
out = out / (np.max(np.abs(out)) + 1e-9) * 0.9
wavfile.write(dst, sr, (out * 32767).astype(np.int16))
print("outdoors", dst)
