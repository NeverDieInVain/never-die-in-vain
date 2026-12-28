"""The 57 mm AP slug's hit into BETA flesh (the Developer 2026-10-16: "the autocannon has an explosive
effect despite being an AP weapon"), as WAV takes:

  ac57_hit_1..4   a sharp, penetrating crack-thud: the slug's snap on the hide, a short hard thud
                  (no boom, no rumbling tail: nothing explodes), the tearing wet punch of it going
                  through, and a little spatter of shards out of the far side.

Layers: the SFX room's ElevenLabs takes for the 120 mm slug into flesh (ap-slug-flesh-*.mp3, 2026-10-08),
pitched up and gated tight, under synthesized transients (an N-wave crack, a swept-sine thud, a second
smaller crack as it leaves). Played by Weapons._slug_wound for the 57 mm (FleshAudio's thwacks under it).

Needs numpy + scipy, ffmpeg on PATH.
Usage: python tools/make_ac57_hit.py audio/sfx docs/rooms/sfx/audio
"""
import glob
import os
import subprocess
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 48000
OUT = sys.argv[1]
SRC = sys.argv[2]
os.makedirs(OUT, exist_ok=True)


def decode(path, rate=1.0):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(int(SR / rate)), "-f", "s16le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0


def src(pattern, rate=1.0):
    return decode(sorted(glob.glob(os.path.join(SRC, pattern)))[0], rate)


def f(x, kind, fc, order=2):
    return sosfilt(butter(order, fc, btype=kind, fs=SR, output="sos"), x)


def t_axis(sec):
    return np.arange(int(sec * SR)) / SR


def zeros(sec):
    return np.zeros(int(sec * SR))


def mix(dst, x, at=0.0, gain=1.0):
    o = int(at * SR)
    n = min(len(x), len(dst) - o)
    if n > 0:
        dst[o:o + n] += x[:n] * gain
    return dst


def norm(x, db=0.0):
    return x * (10 ** (db / 20) / (np.max(np.abs(x)) + 1e-12))


def env_gate(x, hold, tau, attack=0.0005):
    t = np.arange(len(x)) / SR
    e = np.where(t < hold, 1.0, np.exp(-(t - hold) / tau))
    e *= np.minimum(1.0, t / max(attack, 1e-6))
    return x * e


def onset(x, thresh_db=-30.0):
    pk = np.max(np.abs(x)) + 1e-12
    i = np.argmax(np.abs(x) > pk * 10 ** (thresh_db / 20))
    return x[max(i - int(0.002 * SR), 0):]


def crack(rng, length=0.035, lo=1200, hi=10000):
    n = zeros(length + 0.01)
    k = int(rng.uniform(0.0005, 0.0009) * SR)
    n[:k] = 1.0 - 2.0 * np.arange(k) / k
    t = t_axis(length)
    mix(n, rng.uniform(-1, 1, len(t)) * np.exp(-t / rng.uniform(0.003, 0.005)), 0.0003, 0.8)
    return f(f(n, "highpass", lo), "lowpass", hi)


def thud(rng, f0, f1, tau, length=0.25, drive=2.2):
    t = t_axis(length)
    fr = f1 + (f0 - f1) * np.exp(-t / 0.012)
    x = np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.exp(-t / tau) * np.minimum(1.0, t / 0.0005)
    return np.tanh(x * drive) / np.tanh(drive)


def noise_burst(rng, lo, hi, tau, length=0.2):
    t = t_axis(length)
    x = rng.uniform(-1, 1, len(t)) * np.exp(-t / tau) * np.minimum(1.0, t / 0.0004)
    return f(f(x, "highpass", lo, 2), "lowpass", hi, 2)


def finish(x, name, peak_db=-1.0, fade=0.03):
    x = f(x, "highpass", 40, 2)
    x = norm(x, peak_db)
    n = int(fade * SR)
    x[-n:] *= np.linspace(1.0, 0.0, n)
    path = os.path.join(OUT, name + ".wav")
    a = np.clip(x * 32767, -32767, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(a.tobytes())
    print(path)


for i in range(4):
    rng = np.random.default_rng(5700 + i)
    out = zeros(0.42)
    mix(out, norm(crack(rng)), 0.0, 0.85)  # the snap on the hide
    mix(out, norm(thud(rng, rng.uniform(170, 210), rng.uniform(80, 95), rng.uniform(0.022, 0.03))), 0.0015, 0.95)  # the hard, short thud
    meat = onset(src(["ap-slug-flesh-a*.mp3", "ap-slug-flesh-c*.mp3"][i % 2], rate=rng.uniform(1.18, 1.3)))
    mix(out, norm(env_gate(f(meat, "highpass", 110), 0.035, 0.045)), 0.002, 0.7)  # the wet punch, tight
    crunch = onset(src("ap-slug-flesh-b*.mp3", rate=rng.uniform(1.2, 1.35)))
    mix(out, norm(env_gate(f(crunch, "highpass", 900), 0.03, 0.04)), rng.uniform(0.002, 0.006), 0.45)
    ex = rng.uniform(0.016, 0.026)  # out of the far side: a smaller crack and a tearing wet spurt
    mix(out, norm(crack(rng, 0.025, 1800, 9000)), ex, 0.35)
    mix(out, norm(noise_burst(rng, 500, 3500, rng.uniform(0.018, 0.026))), ex, 0.4)
    for k in range(rng.integers(3, 6)):  # shards
        mix(out, norm(noise_burst(rng, 2000, 8000, 0.001, 0.015)), ex + rng.uniform(0.0, 0.05), rng.uniform(0.12, 0.25))
    finish(np.tanh(out * 1.6) / np.tanh(1.6), "ac57_hit_%d" % (i + 1))
