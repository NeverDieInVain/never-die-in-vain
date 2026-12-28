"""Trailer v4 battle cry: the full-power gate (the Developer: a battle cry yelled at full exertion and volume, the WHOLE
line yelled fast, not spoken then screamed; round 5's fading takes "whining").
    python tools/trailer/cry_power.py --ref <reference.wav> <take.wav> [...]
Every take is levelled to the same peak by record.mjs, so loudness here means density: how much of the time the voice
sits near its peak. From a 10 ms envelope (dB re the take's loudest 10 ms):
  hold      the closing held vowel (the last stretch within 10 dB of the peak, as cry_gaps.py) and its mean level
  words     everything voiced before the hold: its length (the rush) and its mean level
  lead      hold level - words level (the words must already be yelled: within --lead dB, default 6)
  dens      the hold's mean level against the reference's (the take must be at least as dense: >= -1 dB)
  gap       the longest pause in the words (<= 0.12 s)
POWER when the rush is 0.7-1.7 s, the lead within --lead, the hold at least 0.5 s and as dense as the reference, and no gap;
else the first reason it fails."""
import sys

import numpy as np
from scipy.io import wavfile

args = sys.argv[1:]
lead_max = float(args[args.index("--lead") + 1]) if "--lead" in args else 6.0
ref = args[args.index("--ref") + 1]
files = [a for i, a in enumerate(args) if not a.startswith("--") and not (i and args[i - 1] in ("--ref", "--lead"))]


def measure(f):
    sr, x = wavfile.read(f)
    x = x.astype(np.float32) / 32768 if x.dtype == np.int16 else x.astype(np.float32)
    if x.ndim > 1:
        x = x.mean(1)
    hop = sr // 100
    n = len(x) // hop
    r = np.sqrt((x[:n * hop].reshape(n, hop) ** 2).mean(1)) + 1e-9
    db = 20 * np.log10(r / r.max())
    voiced = np.where(db > -30)[0]
    a, e = voiced[0], voiced[-1]
    loud = db > -10
    h = e
    while h > a and not loud[h]:
        h -= 1
    end_h, miss = h, 0
    while h > a:
        if loud[h - 1]:
            miss = 0
        else:
            miss += 1
            if miss > 6:
                h += miss - 1
                break
        h -= 1
    hold_db = 20 * np.log10(np.sqrt((r[h:end_h + 1] ** 2).mean()) / r.max())
    w = db[a:h]
    wv = r[a:h][w > -30]
    words_db = 20 * np.log10(np.sqrt((wv ** 2).mean()) / r.max()) if len(wv) else -99.0
    gap = run = 0
    for q in w < -30:
        run = run + 1 if q else 0
        gap = max(gap, run)
    return dict(rush=(h - a) / 100.0, hold=(end_h - h + 1) / 100.0, hold_db=hold_db, words_db=words_db, gap=gap / 100.0,
                onset=h / 100.0, end=(e + 1) / 100.0, len=len(x) / sr)


R = measure(ref)
print("REF %-30s rush %.2f hold %.2f hold %.1f dB words %.1f dB" % (ref.replace("\\", "/").split("/")[-1], R["rush"], R["hold"], R["hold_db"], R["words_db"]))
for f in files:
    m = measure(f)
    lead = m["hold_db"] - m["words_db"]
    dens = m["hold_db"] - R["hold_db"]
    why = ("RUSH %.2f" % m["rush"] if not 0.7 <= m["rush"] <= 1.7 else "SPOKEN-LEAD" if lead > lead_max else
           "SHORT-HOLD" if m["hold"] < 0.5 else "THIN" if dens < -1.0 else "GAP" if m["gap"] > 0.12 else "POWER")
    print("%-28s len %4.2f  rush %4.2f  ai_onset %4.2f  hold %4.2f  voice_end %4.2f  words %5.1f dB  hold %5.1f dB  lead %4.1f  dens %+5.1f  gap %.2f  %s" % (
        f.replace("\\", "/").split("/")[-1], m["len"], m["rush"], m["onset"], m["hold"], m["end"], m["words_db"], m["hold_db"], lead, dens, m["gap"], why))
