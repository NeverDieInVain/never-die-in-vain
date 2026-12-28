"""Trailer v4 battle cry: shorten a take's held vowel to a target length with a natural fade (never a hard cut).
    python tools/trailer/cry_trim.py <in.wav> <out.wav> <ai_onset_s> <target_hold_s> [fade_s]
The voice runs untouched until onset + target - fade, then fades out over fade s (default 0.22: an equal-power
curve, like the breath giving out), then 0.15 s of silence. Measure the onset with cry_gaps.py."""
import sys

import numpy as np
from scipy.io import wavfile

src, dst, onset, target = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
fade = float(sys.argv[5]) if len(sys.argv) > 5 else 0.22
sr, x = wavfile.read(src)
x = x.astype(np.float32) / 32768 if x.dtype == np.int16 else x.astype(np.float32)
end = int((onset + target) * sr)
f0 = end - int(fade * sr)
if end >= len(x):
    raise SystemExit("the hold is already shorter than the target")
y = x[:end].copy()
k = np.arange(end - f0) / float(end - f0)
y[f0:end] *= np.cos(k * np.pi / 2)
y = np.concatenate([y, np.zeros(int(0.15 * sr), np.float32)])
wavfile.write(dst, sr, (np.clip(y, -1, 1) * 32767).astype(np.int16))
print("%s: held %.2f s from %.2f, fade %.2f -> %s" % (src, target, onset, fade, dst))
