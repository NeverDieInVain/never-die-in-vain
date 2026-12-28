"""Synthesise audio/sfx/spark_buzz_loop.wav: the torn-off pintle's sparking stalk.

An electrical arc on a severed power feed: a rough 100 Hz buzz (clipped, rich in harmonics) that
keeps catching and dropping out, a fizzing high crackle under it, and now and then a hard snap.
4 s, mono 44.1 kHz 16-bit, seamless (the tail is crossfaded into the head). Played looped by
Weapons (the cockpit, own pintle lost) and MechModel (an AudioStreamPlayer3D at other machines'
stumps). Deterministic (seeded): re-running gives the same file.

    python tools/make_spark_buzz.py
"""
import wave
import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
DUR = 4.0
XF = 0.25  # crossfade (s)
rng = np.random.default_rng(1207)
n = int(SR * (DUR + XF))
t = np.arange(n) / SR

# The arc catching and dropping: a gate of random on/off spells (fast attack, short release).
gate = np.zeros(n)
i = 0
while i < n:
    on = int(SR * rng.uniform(0.04, 0.35))
    off = int(SR * rng.uniform(0.02, 0.4))
    lvl = rng.uniform(0.45, 1.0)
    gate[i:i + on] = lvl
    i += on + off
sos_g = butter(1, 60, 'low', fs=SR, output='sos')
gate = sosfilt(sos_g, gate)

# The buzz: a slightly wandering 100 Hz, hard-clipped into a raspy square-ish tone.
f0 = 100.0 + 3.0 * np.sin(2 * np.pi * 0.7 * t) + rng.normal(0, 0.6, n).cumsum() / np.sqrt(np.arange(1, n + 1)) * 0.0
ph = 2 * np.pi * np.cumsum(f0) / SR
buzz = np.sin(ph) + 0.5 * np.sin(2 * ph + 0.3) + 0.35 * np.sin(3 * ph + 1.1) + 0.2 * np.sin(5 * ph)
buzz = np.tanh(buzz * 3.0)
buzz += 0.25 * rng.normal(0, 1, n) * (np.sin(ph) > 0.6)  # the arc spitting on each peak
buzz = sosfilt(butter(2, [70, 6000], 'band', fs=SR, output='sos'), buzz)

# The fizz: band-passed noise riding the gate, rougher when the arc is strong.
fizz = sosfilt(butter(2, [2500, 12000], 'band', fs=SR, output='sos'), rng.normal(0, 1, n))

# Crackle: clustered impulses (Poisson bursts) through a high-pass, plus a few hard snaps.
imp = np.zeros(n)
k = 0
while k < n:
    k += int(SR * rng.exponential(0.09))
    for _ in range(rng.integers(3, 18)):
        j = k + int(SR * rng.exponential(0.004))
        if j < n:
            imp[j] += rng.uniform(-1, 1) * rng.uniform(0.3, 1.0)
    k += 1
crack = sosfilt(butter(2, 1800, 'high', fs=SR, output='sos'), imp)
snaps = np.zeros(n)
for _ in range(int(DUR * 1.5)):
    j = int(rng.uniform(0, n - SR * 0.05))
    L = int(SR * rng.uniform(0.006, 0.02))
    snaps[j:j + L] += rng.normal(0, 1, L) * np.exp(-np.arange(L) / (L * 0.25)) * rng.uniform(1.5, 2.5)
snaps = sosfilt(butter(2, 900, 'high', fs=SR, output='sos'), snaps)

x = buzz * gate * 0.55 + fizz * (0.08 + 0.22 * gate) + crack * 0.9 + snaps * 0.5
x /= np.max(np.abs(x)) + 1e-9

# Seamless loop: crossfade the extra tail into the head.
m = int(SR * DUR)
xf = int(SR * XF)
w = np.linspace(0, 1, xf)
out = x[:m].copy()
out[:xf] = x[:xf] * w + x[m:m + xf] * (1 - w)
out = np.tanh(out * 1.4) / np.tanh(1.4) * 0.89

with wave.open("audio/sfx/spark_buzz_loop.wav", "wb") as f:
    f.setnchannels(1)
    f.setsampwidth(2)
    f.setframerate(SR)
    f.writeframes((out * 32767).astype(np.int16).tobytes())
print("audio/sfx/spark_buzz_loop.wav", len(out) / SR, "s")
