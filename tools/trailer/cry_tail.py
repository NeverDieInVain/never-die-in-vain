"""Trailer v4 battle cry: rebuild the locked take's end so the held "aiii" carries through the beat drop and dies away.
    python tools/trailer/cry_tail.py <raw.wav> <out.wav> --full <s> --decay <s> [--head 0.78] [--onset 2.26] [--wet 0.0]
From the raw take (the TTS output before any trim): the grunt cut at --head (6 ms fade-in); the held vowel (from --onset
in the raw) untouched for --full s; then a release over --decay s, exponential (linear in dB, 0 to -45 dB) on the
vowel's own continuation. The raw take stops at full power at its end (the TTS truncates the vowel), so where the
release would outrun the raw audio the dry voice is spent by then (it reaches -45 dB at the raw end) and --wet adds a
small room (a decaying-noise impulse, RT60 --rt, default 1.3 s) under the release so it blooms off naturally instead of stopping.
Prints the measured ends (-30 / -40 dB re the loudest 10 ms) and the held vowel's onset in the output file."""
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, lfilter

a = sys.argv[1:]
opt = lambda k, d: float(a[a.index(k) + 1]) if k in a else d
raw, out = a[0], a[1]
head, onset, full, decay, wet, rt = opt("--head", 0.78), opt("--onset", 2.26), opt("--full", 1.0), opt("--decay", 0.6), opt("--wet", 0.0), opt("--rt", 1.3)
sr, x = wavfile.read(raw)
x = x.astype(np.float32) / 32768
x = x[int(head * sr):]
h0 = onset - head
f0 = int((h0 + full) * sr)
f1 = int((h0 + full + decay) * sr)
end = min(f1, len(x))
dry = x[:end].copy()
n = int(0.006 * sr)
dry[:n] *= np.sin(np.linspace(0, np.pi / 2, n)) ** 2
k = (np.arange(f0, end) - f0) / float(f1 - f0)
dry[f0:end] *= 10 ** (-45 * k / 20)
if end < f1:  # (the raw ran out first: a short 15 ms close, by then far down the release)
    m = int(0.015 * sr)
    dry[-m:] *= np.linspace(1, 0, m)
y = np.concatenate([dry, np.zeros(int(2.0 * sr), np.float32)])
if wet > 0:
    t = np.arange(int(1.3 * rt * sr)) / sr
    rng = np.random.default_rng(7)
    ir = rng.standard_normal(len(t)).astype(np.float32) * np.exp(-6.9 * t / rt)
    b, aa = butter(2, 3500 / (sr / 2))
    ir = lfilter(b, aa, ir)
    ir[: int(0.012 * sr)] = 0  # (pre-delay)
    ir /= np.sqrt((ir ** 2).sum())
    src = np.zeros_like(y)
    src[f0 - int(0.3 * sr):len(dry)] = dry[f0 - int(0.3 * sr):]  # (the room only on the held vowel's last stretch)
    y = y + wet * fftconvolve(src, ir)[: len(y)].astype(np.float32)
hop = sr // 100
r = np.array([np.sqrt((y[i:i + hop] ** 2).mean()) for i in range(0, len(y) - hop, hop)]) + 1e-9
db = 20 * np.log10(r / r.max())
e30 = (np.where(db > -30)[0][-1] + 1) / 100
e40 = (np.where(db > -40)[0][-1] + 1) / 100
y = y[: int((e40 + 0.25) * sr)]
peak = np.abs(y).max()
if peak > 0.97:
    y *= 0.97 / peak
wavfile.write(out, sr, (y * 32767).astype(np.int16))
print("%s: ai_onset %.2f  full to %.2f  release %.2f-%.2f%s  -30 dB end %.2f  -40 dB end %.2f  file %.2f" % (
    out, h0, h0 + full, h0 + full, h0 + full + decay, "  (raw ends %.2f, room %.2f)" % (len(x) / sr, wet) if end < f1 or wet else "",
    e30, e40, len(y) / sr))
