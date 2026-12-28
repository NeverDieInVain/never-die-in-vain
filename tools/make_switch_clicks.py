"""Synthesise the cockpit switchgear clicks (audio/sfx/sw_*.wav) for the pilot's hand gestures.

  sw_detent_1..3  the rifle fire selector's detent under the thumb (4): a tight, bright snap
  sw_button_1..3  a small panel push-button / MFD bezel key (F7, B, F, Y): a soft tactile tick
  sw_knob_1..2    a rotary knob's detent (F7, SCREEN LOOK): a ratchety double tick
  sw_hat_1..2     the throttle hat pushed (Z, zoom): a short plasticky click
  sw_cover_1..2   the self-destruct's spring-loaded red cover flipped up (K, first press): a clack
                  with a little spring ring after it
  sw_heavy_1..2   the self-destruct button driven home (K, second press): a heavy, deliberate
                  low thunk with a latch catching under it

Mono 44.1 kHz 16-bit, short (40-450 ms), deterministic (seeded): re-running gives the same files.
Played through Sfx (CockpitDress at the moment the fingertip / thumb makes contact).

    python tools/make_switch_clicks.py
"""
import os
import wave
import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "audio", "sfx")
rng = np.random.default_rng(4417)


def env(n, a, d):
    """Attack a samples, exponential decay with time constant d samples."""
    t = np.arange(n)
    e = np.exp(-t / max(d, 1.0))
    if a > 0:
        e[:a] *= np.linspace(0.0, 1.0, a)
    return e


def burst(n, lo, hi, a, d, amp=1.0):
    x = rng.normal(0, 1, n)
    x = sosfilt(butter(2, [lo, hi], 'band', fs=SR, output='sos'), x)
    return x * env(n, a, d) * amp


def ring(n, f, d, amp=1.0, ph=0.0):
    t = np.arange(n) / SR
    return np.sin(2 * np.pi * f * t + ph) * np.exp(-t * SR / d) * amp


def place(buf, x, at):
    i = int(at * SR)
    j = min(len(buf), i + len(x))
    buf[i:j] += x[:j - i]


def write(name, x):
    x = x - np.mean(x)
    pk = np.max(np.abs(x))
    if pk > 0:
        x = x / pk * 0.89
    fade = int(0.004 * SR)
    x[-fade:] *= np.linspace(1.0, 0.0, fade)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    print("wrote", os.path.normpath(path), "%.0f ms" % (len(x) / SR * 1000))


def detent(k):
    n = int(0.07 * SR)
    b = np.zeros(n)
    place(b, burst(int(0.012 * SR), 2500, 9000, 8, 0.0012 * SR, 1.0), 0.0)
    place(b, ring(int(0.04 * SR), 3100 + 260 * k, 0.004 * SR, 0.35), 0.0)
    place(b, burst(int(0.01 * SR), 1200, 5000, 4, 0.0015 * SR, 0.45), 0.006 + 0.001 * k)  # the spring ball seating
    return b


def button(k):
    n = int(0.09 * SR)
    b = np.zeros(n)
    place(b, burst(int(0.015 * SR), 900, 4500, 20, 0.002 * SR, 0.8), 0.0)  # the cap bottoming
    place(b, ring(int(0.05 * SR), 1750 + 140 * k, 0.006 * SR, 0.25), 0.0)
    place(b, burst(int(0.012 * SR), 1500, 6500, 10, 0.0015 * SR, 0.5), 0.045 + 0.004 * k)  # and coming back up
    return b


def knob(k):
    n = int(0.11 * SR)
    b = np.zeros(n)
    for j, at in enumerate([0.0, 0.028 + 0.004 * k]):
        place(b, burst(int(0.01 * SR), 2000, 8000, 6, 0.001 * SR, 1.0 - 0.3 * j), at)
        place(b, ring(int(0.03 * SR), 2600 + 300 * j + 120 * k, 0.003 * SR, 0.3), at)
    return b


def hat(k):
    n = int(0.06 * SR)
    b = np.zeros(n)
    place(b, burst(int(0.01 * SR), 1400, 6000, 6, 0.0012 * SR, 1.0), 0.0)
    place(b, ring(int(0.03 * SR), 2200 + 200 * k, 0.003 * SR, 0.3), 0.0)
    return b


def cover(k):
    n = int(0.32 * SR)
    b = np.zeros(n)
    place(b, burst(int(0.006 * SR), 1500, 7000, 4, 0.001 * SR, 0.35), 0.0)  # the catch letting go
    # The lid swinging up on its spring and slapping its stop: a hollow clack.
    place(b, burst(int(0.03 * SR), 500, 3800, 12, 0.004 * SR, 1.0), 0.045 + 0.005 * k)
    place(b, ring(int(0.12 * SR), 820 + 40 * k, 0.018 * SR, 0.35), 0.045 + 0.005 * k)
    place(b, ring(int(0.12 * SR), 1930 + 70 * k, 0.012 * SR, 0.18), 0.045 + 0.005 * k)
    # The torsion spring ringing on, wobbling.
    t = np.arange(int(0.22 * SR)) / SR
    spr = np.sin(2 * np.pi * (3400 + 120 * k) * t + 2.0 * np.sin(2 * np.pi * 38 * t)) * np.exp(-t / 0.05) * 0.12
    place(b, spr, 0.05 + 0.005 * k)
    place(b, burst(int(0.015 * SR), 700, 3000, 8, 0.002 * SR, 0.3), 0.105 + 0.008 * k)  # a small bounce
    return b


def heavy(k):
    n = int(0.45 * SR)
    b = np.zeros(n)
    # The push: the thick spring giving, a scrape of the plunger in its sleeve.
    place(b, burst(int(0.07 * SR), 300, 2000, int(0.05 * SR), 0.03 * SR, 0.18), 0.0)
    at = 0.07 + 0.006 * k
    # Bottoming out: a deep thunk through the console, then the latch catching hard.
    t = np.arange(int(0.3 * SR)) / SR
    f = 95.0 + 60.0 * np.exp(-t / 0.02)
    thunk = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.07) * 1.0
    place(b, thunk, at)
    place(b, burst(int(0.05 * SR), 120, 900, 20, 0.012 * SR, 0.9), at)
    place(b, ring(int(0.2 * SR), 410 + 25 * k, 0.03 * SR, 0.25), at)
    place(b, burst(int(0.012 * SR), 1800, 7500, 6, 0.0015 * SR, 0.8), at + 0.012)  # the latch
    place(b, ring(int(0.06 * SR), 2650 + 110 * k, 0.006 * SR, 0.3), at + 0.012)
    b = np.tanh(b * 1.6)
    return b


for k in range(3):
    write("sw_detent_%d" % (k + 1), detent(k))
    write("sw_button_%d" % (k + 1), button(k))
for k in range(2):
    write("sw_knob_%d" % (k + 1), knob(k))
    write("sw_hat_%d" % (k + 1), hat(k))
    write("sw_cover_%d" % (k + 1), cover(k))
    write("sw_heavy_%d" % (k + 1), heavy(k))
