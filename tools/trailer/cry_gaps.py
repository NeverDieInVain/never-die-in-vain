"""Trailer v4 battle cry: the speech-gap profile of each take (the Developer: no gaps, a fast rush, then the
end hanging on the last vowel).
    python tools/trailer/cry_gaps.py <take.wav> [...]   [--max-gap 0.12] [--min-hold 1.5]
Per take, from a 10 ms RMS envelope (dB re the take's loudest 10 ms):
  hold   the closing held vowel: the last stretch of voice that stays within 10 dB of the peak, measured back
         from the end of the voice (short dips under 60 ms are bridged)
  rush   from the first sound to the start of the hold (the words before the scream)
  ai_onset  where the hold starts, seconds into the file
  voice_end where the voice ends (the last 10 ms above -30 dB), seconds into the file: the cut places the file
         at drop - 0.08 - voice_end, so the scream ends just before the beat drops (the Developer 2026-10-18)
  gap    the longest run below -30 dB between the first sound and the hold (a pause in the words)
  clip   samples at full scale
  rasp   how torn the held vowel is: 100 x spectral flatness (1-8 kHz) + the roughness of its level (dB)
GAP-REJECT when gap > --max-gap; SHORT when hold < --min-hold; with --target <s>: OFF-TARGET unless the hold is
within 0.15 s of it; CLIP-REJECT on any full-scale sample. Prints one line per take, PASS takes marked."""
import sys

import numpy as np
from scipy.io import wavfile

args = sys.argv[1:]
max_gap = float(args[args.index("--max-gap") + 1]) if "--max-gap" in args else 0.12
min_hold = float(args[args.index("--min-hold") + 1]) if "--min-hold" in args else 1.5
target = float(args[args.index("--target") + 1]) if "--target" in args else None
files = [a for i, a in enumerate(args) if not a.startswith("--") and (i == 0 or not args[i - 1].startswith("--"))]
for f in files:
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
    # the hold: back from the end of the voice while loud (dips under 6 frames bridged)
    h = e
    while h > a and not loud[h]:
        h -= 1
    end_h = h
    miss = 0
    while h > a:
        if loud[h - 1]:
            miss = 0
        else:
            miss += 1
            if miss > 6:
                h += miss - 1
                break
        h -= 1
    hold = (end_h - h + 1) / 100.0
    quiet = db[a:h] < -30
    gap = run = 0
    for q in quiet:
        run = run + 1 if q else 0
        gap = max(gap, run)
    gap /= 100.0
    clip = int((np.abs(x) > 0.985).sum())
    # rasp: how torn the held vowel is. A clean sung vowel is harmonic (energy in narrow peaks, steady); a
    # torn scream is noisy and rough. flat = spectral flatness 1-8 kHz (0 tonal .. 1 noise), averaged over
    # 40 ms frames of the hold; rough = the frame-to-frame wobble of its level (std of the dB steps).
    seg = x[h * hop:(end_h + 1) * hop]
    fr = int(sr * 0.04)
    win = np.hanning(fr)
    freqs = np.fft.rfftfreq(fr, 1.0 / sr)
    band = (freqs >= 1000) & (freqs <= 8000)
    flats, lv = [], []
    for i in range(0, len(seg) - fr, fr // 2):
        s = np.abs(np.fft.rfft(seg[i:i + fr] * win)) ** 2 + 1e-12
        sb = s[band]
        flats.append(np.exp(np.mean(np.log(sb))) / np.mean(sb))
        lv.append(10 * np.log10(np.mean(s)))
    flat = float(np.mean(flats)) if flats else 0.0
    rough = float(np.std(np.diff(lv))) if len(lv) > 2 else 0.0
    rasp = 100 * flat + rough  # (one number to sort by: both up = more ragged)
    verdict = "GAP-REJECT" if gap > max_gap else ("SHORT" if hold < min_hold else "PASS")
    if target is not None:
        verdict = "GAP-REJECT" if gap > max_gap else ("PASS" if abs(hold - target) <= 0.15 else "OFF-TARGET")
    if clip:
        verdict = "CLIP-REJECT"
    print("%-36s len %4.2f  rush %4.2f  ai_onset %4.2f  hold %4.2f  voice_end %4.2f  gap %4.2f  clip %d  rasp %5.1f (flat %.3f rough %.1f)  %s" % (
        f.replace("\\", "/").split("/")[-1], len(x) / sr, (h - a) / 100.0, h / 100.0, hold, (e + 1) / 100.0, gap, clip, rasp, flat, rough, verdict))
