"""Gun feel clips (tools/gunfeel_clip.sh): loudness and spectrum per phase of the --auto=gunfeel script.

  python tools/gunfeel_measure.py <clip.mp4> [more clips...]

Per clip: integrated loudness (EBU R128, ffmpeg's ebur128), true-ish peak, and for each phase of the
script (taps 1-3 s, hand guns 3.2-6.5 s, release 6.5-7.3 s, pylons 7.3-10.8 s, everything 10.8-12.3 s,
release 12.3-13.5 s) the RMS level and the share of energy in five bands: sub < 80 Hz, low 80-250,
mid 250-2k, high 2k-8k, air > 8k. Also the crest factor (peak / RMS: how punchy, how transient) and the
round-to-round modulation at the guns' rates (a chug you can count vs a smeared roar).
Needs numpy + ffmpeg on PATH.
"""
import re, subprocess, sys
import numpy as np

SR = 48000
PHASES = [("taps", 1.0, 3.0), ("hands", 3.2, 6.5), ("release", 6.5, 7.3), ("pylons", 7.3, 10.8),
          ("all", 10.8, 12.3), ("tail", 12.3, 13.5)]
BANDS = [("sub", 20, 80), ("low", 80, 250), ("mid", 250, 2000), ("high", 2000, 8000), ("air", 8000, 20000)]


def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def lufs(path):
    r = subprocess.run(["ffmpeg", "-nostats", "-i", path, "-af", "ebur128=peak=true", "-f", "null", "-"],
                       capture_output=True, text=True).stderr
    i = re.findall(r"I:\s+(-?[\d.]+) LUFS", r)
    lra = re.findall(r"LRA:\s+(-?[\d.]+) LU", r)
    pk = re.findall(r"Peak:\s+(-?[\d.]+) dBFS", r)
    return (float(i[-1]) if i else float("nan"), float(lra[-1]) if lra else float("nan"), float(pk[-1]) if pk else float("nan"))


def momentary(path):
    """ebur128's momentary loudness (400 ms window) every 100 ms: [(t, M LUFS)]."""
    r = subprocess.run(["ffmpeg", "-nostats", "-i", path, "-af", "ebur128", "-f", "null", "-"], capture_output=True, text=True).stderr
    out = []
    for m in re.finditer(r"t:\s*([\d.]+)\s+TARGET:.*?M:\s*(-?[\d.]+)", r):
        out.append((float(m.group(1)), float(m.group(2))))
    return out


def db(x):
    return 20.0 * np.log10(max(x, 1e-9))


def main():
    for path in sys.argv[1:]:
        x = decode(path)
        I, LRA, PK = lufs(path)
        print("%s\n  integrated %.1f LUFS  LRA %.1f LU  peak %.1f dBFS" % (path, I, LRA, PK))
        mom = momentary(path)
        print("  %-8s %7s %7s %6s  %s  %s" % ("phase", "LUFS M", "RMS dB", "crest", " ".join("%5s" % b[0] for b in BANDS), "mod@rate"))
        for name, a, b in PHASES:
            seg = x[int(a * SR):int(b * SR)]
            if seg.size < 1024:
                continue
            rms = np.sqrt(np.mean(seg ** 2))
            crest = db(np.max(np.abs(seg))) - db(rms)
            spec = np.abs(np.fft.rfft(seg * np.hanning(seg.size))) ** 2
            fr = np.fft.rfftfreq(seg.size, 1.0 / SR)
            tot = spec[(fr >= 20)].sum() + 1e-12
            shares = [100.0 * spec[(fr >= lo) & (fr < hi)].sum() / tot for _, lo, hi in BANDS]
            # envelope modulation: the 5 ms RMS envelope's spectrum, its strongest line 2-30 Hz
            hop = int(0.005 * SR)
            env = np.sqrt(np.convolve(seg ** 2, np.ones(hop) / hop, "valid")[::hop])
            env = env - env.mean()
            es = np.abs(np.fft.rfft(env * np.hanning(env.size)))
            ef = np.fft.rfftfreq(env.size, 0.005)
            m = (ef > 2) & (ef < 30)
            k = np.argmax(es[m]) if m.any() else 0
            mod = "%.1f Hz (%.0f%%)" % (ef[m][k], 100.0 * es[m][k] / (es[1:].sum() + 1e-12) * 10) if m.any() else "-"
            ms = [10 ** (v / 10) for t, v in mom if a + 0.2 <= t <= b and v > -70]
            lm = 10 * np.log10(np.mean(ms)) if ms else float("nan")
            print("  %-8s %7.1f %7.1f %6.1f  %s  %s" % (name, lm, db(rms), crest, " ".join("%5.1f" % s for s in shares), mod))


if __name__ == "__main__":
    main()
