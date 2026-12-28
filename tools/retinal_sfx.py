"""The retinal projection's two sounds (the Developer 2026-12-15: "a better fade in / fade out for the retinal heads up display
with a slight sound effect, something sci fi"): synthesised, no samples.
  retinal_on_1.wav   a soft glassy rise opening out into a high shimmer (the picture coming into the eye)
  retinal_off_1.wav  the same glass falling away and closing, a low soft stop under it
Mono 44.1 kHz, peak -8 dBFS (played quietly: Cockpit._retinal_sound).
  python tools/retinal_sfx.py [out_dir]     (default audio/sfx)
"""
import sys, wave
import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
rng = np.random.default_rng(7)


def env(n, a, r, hold=0.0):
    """Raised-cosine in over a s, out over r s, the rest held."""
    e = np.ones(n)
    na, nr = int(a * SR), int(r * SR)
    e[:na] = 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, na))
    e[n - nr:] = 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, nr))
    return e


def glide(f0, f1, n, curve=2.0):
    """A tone gliding f0 -> f1 (eased), phase-continuous."""
    k = np.linspace(0, 1, n) ** (1.0 / curve)
    f = f0 * (f1 / f0) ** k
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def band(x, lo, hi):
    return sosfilt(butter(2, [lo, hi], btype="band", fs=SR, output="sos"), x)


def swept_air(n, f0, f1, parts=24):
    """Noise through a band that slides f0 -> f1: the breath under the tone."""
    out = np.zeros(n)
    x = rng.standard_normal(n)
    edges = np.linspace(0, n, parts + 1).astype(int)
    win = np.zeros(n)
    for i in range(parts):
        fc = f0 * (f1 / f0) ** ((i + 0.5) / parts)
        seg = band(x, fc * 0.8, min(fc * 1.25, SR * 0.45))
        w = np.zeros(n)
        a, b = edges[i], edges[i + 1]
        pad = (b - a)
        lo, hi = max(a - pad, 0), min(b + pad, n)
        w[lo:hi] = np.hanning(hi - lo)
        out += seg * w
        win += w
    return out / np.maximum(win, 1e-3)


def shimmer(n, base, decay):
    """A few inharmonic glass partials, each ringing down at its own rate, slowly beating."""
    t = np.arange(n) / SR
    out = np.zeros(n)
    for mult, amp, det in [(1.0, 1.0, 0.0), (1.503, 0.55, 1.7), (2.01, 0.4, -2.3), (2.76, 0.22, 3.1), (4.07, 0.1, -1.1)]:
        f = base * mult + det
        out += amp * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t * decay * (0.7 + 0.5 * mult))
    return out


def retinal_on():
    n = int(0.95 * SR)
    rise_n = int(0.42 * SR)
    out = np.zeros(n)
    # the rise: two tones a fifth apart, gliding up
    r = glide(310, 1240, rise_n) * 0.5 + glide(465, 1860, rise_n) * 0.25
    out[:rise_n] += r * env(rise_n, 0.12, 0.16) * 0.55
    out[:rise_n] += swept_air(rise_n, 700, 5200) * env(rise_n, 0.2, 0.12) * 0.22
    # it opens: the shimmer from where the rise arrives
    at = int(0.33 * SR)
    sh = shimmer(n - at, 1240, 4.2)
    out[at:] += sh * env(n - at, 0.05, 0.3) * 0.34
    # a tiny soft tick as it locks
    tk = int(0.4 * SR)
    tn = int(0.03 * SR)
    out[tk:tk + tn] += band(rng.standard_normal(tn), 3000, 9000) * np.exp(-np.arange(tn) / (0.004 * SR)) * 0.25
    return out


def retinal_off():
    n = int(0.75 * SR)
    fall_n = int(0.4 * SR)
    out = np.zeros(n)
    f = glide(1180, 250, fall_n, 0.6) * 0.5 + glide(1770, 372, fall_n, 0.6) * 0.2
    out[:fall_n] += f * env(fall_n, 0.03, 0.22) * 0.5
    out[:fall_n] += swept_air(fall_n, 4600, 500) * env(fall_n, 0.04, 0.2) * 0.2
    # the low soft stop under the end of it
    at = int(0.26 * SR)
    m = n - at
    t = np.arange(m) / SR
    out[at:] += np.sin(2 * np.pi * (95 * t + 30 * (1 - np.exp(-t * 18)) / 18)) * np.exp(-t * 11) * env(m, 0.02, 0.2) * 0.5
    return out


def echo(x, delay, gain):
    """One quiet slap: a little room round it."""
    d = int(delay * SR)
    y = np.concatenate([x, np.zeros(d)])
    y[d:] += sosfilt(butter(1, 3500, btype="low", fs=SR, output="sos"), x) * gain
    return y


def save(path, x, peak_db=-8.0):
    x = echo(x, 0.085, 0.22)
    x = x * (10 ** (peak_db / 20.0) / np.max(np.abs(x)))
    fade = int(0.02 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print("%s  %.2f s" % (path, len(x) / SR))


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "audio/sfx"
    save(out + "/retinal_on_1.wav", retinal_on())
    save(out + "/retinal_off_1.wav", retinal_off())
