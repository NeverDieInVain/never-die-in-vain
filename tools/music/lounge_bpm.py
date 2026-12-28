#!/usr/bin/env python3
"""The lounge playlist's tempo, for the dance floor (scripts/dance_floor.gd): BPM and the first beat.

  python tools/music/lounge_bpm.py            -> data/lounge_bpm.json

Each track in audio/lounge_music is decoded with ffmpeg (mono, 11025 Hz), an onset envelope is taken
(spectral flux, 128-sample hops), the tempo is the autocorrelation comb (beat, 2, 4, 8 beats) peak in 80..170 BPM (a gentle bias
toward ~120 so a half / double tempo doesn't win on a hair), and the beat offset is the phase whose comb
of beats collects the most onset energy. Cheap and offline; the game only reads the JSON.
"""
import json
import os
import subprocess
import sys

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MUSIC = os.path.join(ROOT, "audio", "lounge_music")
OUT = os.path.join(ROOT, "data", "lounge_bpm.json")
SR = 11025
HOP = 128
WIN = 512


def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "quiet", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "s16le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0


def onset_env(x):
    n = 1 + (len(x) - WIN) // HOP
    idx = np.arange(WIN)[None, :] + HOP * np.arange(n)[:, None]
    frames = x[idx] * np.hanning(WIN)[None, :]
    mag = np.log1p(10.0 * np.abs(np.fft.rfft(frames, axis=1)))
    flux = np.maximum(np.diff(mag, axis=0), 0.0).sum(axis=1)
    flux -= np.convolve(flux, np.ones(64) / 64.0, mode="same")  # (local mean off: the hits, not the loudness)
    return np.maximum(flux, 0.0)


def tempo(env):
    fps = SR / HOP
    env = env - env.mean()
    n = 1 << int(np.ceil(np.log2(2 * len(env))))
    f = np.fft.rfft(env, n)
    ac = np.fft.irfft(f * np.conj(f), n)[: len(env)]
    ac /= ac[0]

    def at(lag):
        lo = int(np.floor(lag))
        if lo + 1 >= len(ac):
            return 0.0
        w = lag - lo
        return ac[lo] * (1 - w) + ac[lo + 1] * w

    best, best_s = 120.0, -1e18
    for bpm10 in range(800, 1701):
        bpm = bpm10 / 10.0
        lag = 60.0 * fps / bpm
        # (a comb: the beat, the bar's half and the bar line up too; a wrong tempo's lags fall off them)
        s = at(lag) + 0.7 * at(2 * lag) + 0.5 * at(4 * lag) + 0.35 * at(8 * lag)
        s *= np.exp(-0.5 * (np.log2(bpm / 120.0) / 1.2) ** 2)  # (the tempo prior)
        if s > best_s:
            best, best_s = bpm, s
    return best


def offset(env, bpm):
    fps = SR / HOP
    period = 60.0 * fps / bpm
    best, best_s = 0.0, -1.0
    for k in range(64):
        ph = period * k / 64.0
        pos = np.arange(ph, len(env) - 1, period)
        s = env[np.round(pos).astype(int)].sum()
        if s > best_s:
            best, best_s = ph / fps, s
    return best


def main():
    out = {}
    for f in sorted(os.listdir(MUSIC)):
        if not f.lower().endswith((".mp3", ".ogg", ".wav")):
            continue
        x = decode(os.path.join(MUSIC, f))
        env = onset_env(x[: SR * 120])  # (the first two minutes)
        bpm = tempo(env)
        off = offset(env, bpm)
        out[f] = {"bpm": round(bpm, 1), "offset": round(off, 3)}
        print("%-28s %6.1f BPM  first beat %.3f s" % (f, bpm, off))
    with open(OUT, "w", encoding="utf-8") as fh:
        json.dump({"_doc": "tools/music/lounge_bpm.py: each lounge track's tempo and first beat (s), for the dance floor",
                   "tracks": out}, fh, indent=1)
    print("wrote", OUT)


if __name__ == "__main__":
    sys.exit(main())
