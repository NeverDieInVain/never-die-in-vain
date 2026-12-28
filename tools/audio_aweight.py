"""Band shares of a sound's energy, plain and A-weighted (what the ear hears of it), for comparing gun takes
against reference recordings (tools/make_autocannon.py, 2026-10-16).
  python tools/audio_aweight.py <file> [more...]     (any format ffmpeg reads)
"""
import subprocess, sys
import numpy as np

SR = 48000
B = [(20, 60), (60, 120), (120, 250), (250, 500), (500, 1000), (1000, 2000), (2000, 4000), (4000, 8000), (8000, 16000)]


def decode(p):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def aw(f):
    f2 = f * f
    ra = (12194.0 ** 2 * f2 * f2) / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194.0 ** 2) + 1e-30)
    return ra * ra / (0.7943 ** 2)  # power, 0 dB at 1 kHz


def main():
    print("%-34s %s   %s" % ("file", " ".join("%5d" % lo for lo, _ in B), "A-weighted: " + " ".join("%5d" % lo for lo, _ in B)))
    for p in sys.argv[1:]:
        x = decode(p)
        s = np.abs(np.fft.rfft(x)) ** 2
        fr = np.fft.rfftfreq(len(x), 1.0 / SR)
        sa = s * aw(fr)
        t1 = s[fr > 20].sum() + 1e-12
        t2 = sa[fr > 20].sum() + 1e-12
        a = " ".join("%5.1f" % (100 * s[(fr >= lo) & (fr < hi)].sum() / t1) for lo, hi in B)
        b = " ".join("%5.1f" % (100 * sa[(fr >= lo) & (fr < hi)].sum() / t2) for lo, hi in B)
        print("%-34s %s   %s" % (p.replace("\\", "/").split("/")[-1][:34], a, b))


if __name__ == "__main__":
    main()
