"""Compare the live cockpit synth with the baked one (scripts/cockpit_baked.gd) from one --cockpit-synth=both run.

  python tools/cockpit_ab.py <mixrec dir> <scene> <out dir> [--skip S]

The run (--cockpit-synth=both --mixrec=<dir>) plays both at once from the same frame state and events: the live
generator on the CockpitLive bus, the baked players on Cockpit, each recorded before its fader. This trims both
to the same span (the live take moved up by its generator's lag, from --skip s in, to the shorter one's end), writes <out>/<scene>_live.wav and
<out>/<scene>_baked.wav, and prints the match: integrated loudness (ffmpeg ebur128), the 400 ms loudness
envelope (mean / worst gap, correlation) and the long-term spectrum per third-octave band (dB gaps), plus the
loudest third-octave bands' worst gap.
"""
import json
import os
import re
import subprocess
import sys
import wave
import numpy as np

FFMPEG = os.environ.get("FFMPEG", "ffmpeg")


def read(path):
    with wave.open(path, "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32768.0
    return x.reshape(-1, ch).mean(axis=1), sr


def write(path, x, sr):
    y = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(y.tobytes())


def lufs(path):
    r = subprocess.run([FFMPEG, "-hide_banner", "-nostats", "-i", path, "-af", "ebur128=peak=true", "-f", "null", "-"],
                       capture_output=True, text=True)
    i = re.findall(r"I:\s+(-?[\d.]+|-inf) LUFS", r.stderr)
    lra = re.findall(r"LRA:\s+(-?[\d.]+) LU", r.stderr)
    pk = re.findall(r"Peak:\s+(-?[\d.]+|-inf) dBFS", r.stderr)
    f = lambda v: float(v) if v not in ("-inf",) else -99.0
    return f(i[-1]) if i else -99.0, f(lra[-1]) if lra else 0.0, f(pk[-1]) if pk else -99.0


def env_db(x, sr, win=0.4):
    n = int(win * sr)
    m = len(x) // n
    r = np.sqrt(np.mean(x[:m * n].reshape(m, n) ** 2, axis=1) + 1e-12)
    return 20 * np.log10(r)


def latency(live, baked, sr, most=0.4):
    """Samples the live take lags the baked one (the 10 ms envelopes' best cross-correlation, up to `most` s)."""
    h = int(0.01 * sr)
    m = min(len(live), len(baked)) // h
    el = np.sqrt(np.mean(live[:m * h].reshape(m, h) ** 2, axis=1))  # (linear: the loud events line it up)
    eb = np.sqrt(np.mean(baked[:m * h].reshape(m, h) ** 2, axis=1))
    el -= el.mean()
    eb -= eb.mean()
    best, bk = -1e30, 0
    for k in range(0, int(most / 0.01) + 1):
        c = float(np.dot(el[k:], eb[:m - k]))
        if c > best:
            best, bk = c, k
    return bk * h


def bands(x, sr):
    nfft = 8192
    hop = nfft // 2
    win = np.hanning(nfft)
    acc = np.zeros(nfft // 2 + 1)
    k = 0
    for i in range(0, len(x) - nfft, hop):
        acc += np.abs(np.fft.rfft(x[i:i + nfft] * win)) ** 2
        k += 1
    acc /= max(k, 1)
    fr = np.fft.rfftfreq(nfft, 1.0 / sr)
    centres = [25 * 2 ** (i / 3) for i in range(0, 30)]
    out = []
    for c in centres:
        lo, hi = c / 2 ** (1 / 6), c * 2 ** (1 / 6)
        if hi > sr / 2:
            break
        sel = (fr >= lo) & (fr < hi)
        out.append((c, 10 * np.log10(acc[sel].sum() + 1e-20)))
    return out


def main():
    rec, scene, out = sys.argv[1], sys.argv[2], sys.argv[3]
    skip = 1.0
    if "--skip" in sys.argv:
        skip = float(sys.argv[sys.argv.index("--skip") + 1])
    live, sr = read(os.path.join(rec, "CockpitLive.wav"))
    baked, sr2 = read(os.path.join(rec, "Cockpit.wav"))
    assert sr == sr2
    # The live generator runs a buffer ahead of the mixer (up to its 0.12 s): its sound comes out later than the
    # baked players' (which start in the next mix). Line them up on the envelopes' cross-correlation first.
    lag = latency(live, baked, sr)
    live = live[lag:]
    a = int(skip * sr)
    end = min(len(live), len(baked))
    end = min(end, int(np.flatnonzero(live[:end])[-1]) + 1, int(np.flatnonzero(baked[:end])[-1]) + 1)  # (no recorded tail of silence)
    n = end - a
    live, baked = live[a:a + n], baked[a:a + n]
    os.makedirs(out, exist_ok=True)
    pl, pb = os.path.join(out, scene + "_live.wav"), os.path.join(out, scene + "_baked.wav")
    write(pl, live, sr)
    write(pb, baked, sr)
    il, lral, pkl = lufs(pl)
    ib, lrab, pkb = lufs(pb)
    el, eb = env_db(live, sr), env_db(baked, sr)
    keep = (el > -90) & (eb > -90)
    gap = (eb - el)[keep]
    corr = float(np.corrcoef(el[keep], eb[keep])[0, 1]) if keep.sum() > 2 else 0.0
    bl, bb = bands(live, sr), bands(baked, sr)
    loud = max(v for _, v in bl)
    rows = [(c, vl, vb) for (c, vl), (_, vb) in zip(bl, bb)]
    main_rows = [r for r in rows if r[1] > loud - 30]  # the bands within 30 dB of the loudest
    worst = max(main_rows, key=lambda r: abs(r[2] - r[1]))
    res = {"scene": scene, "seconds": round(n / sr, 2), "live_lag_ms": round(1000.0 * lag / sr), "lufs_live": il, "lufs_baked": ib, "lufs_gap": round(ib - il, 2),
           "lra_live": lral, "lra_baked": lrab, "peak_live": pkl, "peak_baked": pkb,
           "env_gap_mean": round(float(gap.mean()), 2) if len(gap) else 0.0,
           "env_gap_abs_mean": round(float(np.abs(gap).mean()), 2) if len(gap) else 0.0,
           "env_corr": round(corr, 3),
           "band_worst": [round(worst[0]), round(worst[2] - worst[1], 2)],
           "band_abs_mean": round(float(np.mean([abs(r[2] - r[1]) for r in main_rows])), 2),
           "bands": [[round(c), round(vl, 1), round(vb, 1)] for c, vl, vb in rows]}
    print("COCKPIT_AB " + json.dumps({k: v for k, v in res.items() if k != "bands"}))
    print("  band Hz  live dB  baked dB  gap")
    for c, vl, vb in rows:
        if vl > loud - 40:
            print("  %6.0f  %7.1f  %8.1f  %+5.1f" % (c, vl, vb, vb - vl))
    with open(os.path.join(out, scene + "_match.json"), "w") as f:
        json.dump(res, f, indent=1)


if __name__ == "__main__":
    main()
