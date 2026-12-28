"""Trailer v4 battle cry: does the scream die away on its own? (the Developer: no cut-off, no artificial fade)
    python tools/trailer/cry_decay.py <take.wav> [...]
From a 10 ms loudness envelope (dB re the take's loudest 10 ms):
  hold_end  the last moment the voice is within 6 dB of its peak (the scream at full power ends)
  end40     the last moment above -40 dB (the voice has died away)
  decay     end40 - hold_end: how long it takes to die away (wanted 0.8-2.0 s)
  tail50    the level of the file's last 50 ms (must be under -40 dB: else the TTS cut it off)
  rebound   the biggest rise inside the decay above its lowest point so far (a new syllable or a restart: under 8 dB)
  ai_onset  where the held vowel starts (the last loud stretch, as cry_gaps.py); gap: the longest pause before it
NATURAL when tail50 < -40, 0.8 <= decay <= 2.0, rebound < 8 (from a -45 dB floor) and gap <= 0.12; else the first reason it fails."""
import sys

import numpy as np
from scipy.io import wavfile

for f in sys.argv[1:]:
    sr, x = wavfile.read(f)
    x = x.astype(np.float32) / 32768 if x.dtype == np.int16 else x.astype(np.float32)
    if x.ndim > 1:
        x = x.mean(1)
    hop = sr // 100
    n = len(x) // hop
    r = np.sqrt((x[:n * hop].reshape(n, hop) ** 2).mean(1)) + 1e-9
    db = 20 * np.log10(r / r.max())
    loud = np.where(db > -6)[0]  # (the scream at near full power: within 6 dB of its peak)
    hold_end = loud[-1]
    above = np.where(db > -40)[0]
    end40 = above[-1] + 1
    tail50 = 20 * np.log10(np.sqrt((x[-int(0.05 * sr):] ** 2).mean()) / r.max() + 1e-9)
    seg = db[hold_end:end40]
    lo, rebound = 0.0, 0.0
    for v in seg:
        lo = min(lo, max(v, -45.0))  # (floored: silence then a breath is not a 60 dB "rebound")
        rebound = max(rebound, v - lo)
    # the held vowel's start: back from hold_end while loud (dips under 60 ms bridged), as cry_gaps.py
    a = np.where(db > -30)[0][0]
    h, miss = hold_end, 0
    while h > a:
        if db[h - 1] > -6:
            miss = 0
        else:
            miss += 1
            if miss > 6:
                h += miss - 1
                break
        h -= 1
    quiet = db[a:h] < -30
    gap = run = 0
    for q in quiet:
        run = run + 1 if q else 0
        gap = max(gap, run)
    decay = (end40 - hold_end) / 100.0
    why = ("CUT-OFF" if tail50 >= -40 else "DECAY %.2f" % decay if not 0.8 <= decay <= 2.0 else
           "REBOUND" if rebound >= 8 else "GAP" if gap / 100.0 > 0.12 else "NATURAL")
    print("%-24s len %4.2f  ai_onset %4.2f  hold_end %4.2f  end40 %4.2f  decay %4.2f  tail50 %5.1f dB  rebound %4.1f  gap %.2f  %s" % (
        f.replace("\\", "/").split("/")[-1], len(x) / sr, h / 100.0, hold_end / 100.0, end40 / 100.0, decay, tail50, rebound, gap / 100.0, why))
