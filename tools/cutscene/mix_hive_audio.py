#!/usr/bin/env python3
"""THE VOLK DATA's sound: a cheap recorder's mix from the cutscene's own events: the Russian radio over a hiss, the guns as they fire,
the BETA as they die, the hive's rumble; from the cockpit shot on, what he's leaving builds behind him on the open channel (guns,
the pilots dying) until it cuts to static. In a mix of its own, so the sound is the same however the picture was recorded.

  python tools/cutscene/mix_hive_audio.py out.wav
"""
import glob
import json
import os
import subprocess
import sys

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RATE = 48000
D = json.load(open(os.path.join(ROOT, "data", "cutscenes", "hive_footage.json"), encoding="utf8"))
L = float(D["length"])
CUT = float(D["cut_t"])
R0 = float(D["cockpit_spans"][-1][0])  # (the rookie's run: the last cockpit shot)
rng = np.random.default_rng(1978)
MUSIC_DB = 0.5
MUSIC_UNDER = 0.55  # (under a voice)


def load(path):
    raw = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


def bank(pattern):
    return [load(p) for p in sorted(glob.glob(os.path.join(ROOT, "audio", "sfx", pattern))) if not p.endswith(".import")]


mix = np.zeros(int((L + 1.0) * RATE), dtype=np.float32)


def put(x, t, g):
    i = int(t * RATE)
    if i >= len(mix) or i < 0:
        return
    n = min(len(x), len(mix) - i)
    mix[i:i + n] += x[:n] * g




def room(x):
    """The tunnel round a shot: a low thud under it and a slap back off the walls."""
    pad = int(0.32 * RATE)
    out = np.zeros(len(x) + pad, dtype=np.float32)
    out[:len(x)] += x
    low = np.convolve(x, np.ones(240) / 240, "same").astype(np.float32)
    out[:len(x)] += low * 2.2
    for delay, g in ((0.09, 0.32), (0.19, 0.2), (0.3, 0.1)):
        i = int(delay * RATE)
        out[i:i + len(x)] += x * g
    return out


shots = [room(x) for x in bank("ac36_shot_*.wav")]
deaths = bank("beta_death*") or bank("flesh_kill*")
kills = bank("flesh_kill*")
slam = bank("g_slam*")
groan = bank("g_groan*")
print("sounds: %d shots, %d deaths, %d kills, %d slams" % (len(shots), len(deaths), len(kills), len(slam)))

for e in D["events"]:
    t = float(e["t"])
    w = e["do"]
    if w == "fire":
        n = int(float(e["dur"]) * float(e["rate"]))
        for i in range(n):
            put(shots[rng.integers(len(shots))], t + i / float(e["rate"]), 0.3)
    elif w == "kill":
        if kills:
            put(kills[rng.integers(len(kills))], t, 0.35)
        if deaths:
            put(deaths[rng.integers(len(deaths))], t, 0.28)
    elif w == "slam":
        if groan:
            put(groan[0], t - 0.5, 0.5)
        if slam:
            put(slam[0], t + 0.7, 0.9)
    elif w == "boom":
        burst = rng.normal(0, 1, int(1.1 * RATE)).astype(np.float32) * np.exp(-np.linspace(0, 5, int(1.1 * RATE)))
        put(np.convolve(burst, np.ones(40) / 40, "same").astype(np.float32), t, 1.6)

# what he leaves behind him: distant guns on the open channel, thicker and thicker
t = R0 + 0.5
while t < CUT:  # (right up to the carrier dropping: nothing ducks under his last order)
    k = (t - R0) / (CUT - R0)
    if rng.random() < 0.35 + 0.55 * k:
        for i in range(int(rng.integers(5, 14))):
            put(shots[rng.integers(len(shots))], t + i / 15.0, 0.08 + 0.12 * k)
    t += 0.6

# the recorder: hiss, the hive's rumble, a band-limit on all of it (not the voices, they're radio already)
n = len(mix)
tt = np.arange(n) / RATE
rumble = np.convolve(rng.normal(0, 1, n), np.ones(900) / 900, "same") * 0.55 * (0.7 + 0.3 * np.sin(tt * 0.31))
mix = mix + rumble.astype(np.float32)

# the voices on top
for e in D["events"]:
    if e["do"] == "voice":
        v = load(os.path.join(ROOT, e["voice"].replace("res://", "")))
        put(v, float(e["t"]), 0.95 * 10 ** (float(e.get("db", 0.0)) / 20.0))
mix = mix + (rng.normal(0, 1, n) * 0.012).astype(np.float32)

# the channel dies: what's behind him cuts to static under his own voice
cut = int(CUT * RATE)
static = (rng.normal(0, 1, n - cut) * 0.03).astype(np.float32)
mix[cut:] = mix[cut:] * 0.0
put(static, CUT, 1.0)
for e in D["events"]:
    if e["do"] == "voice" and float(e["t"]) >= CUT:
        put(load(os.path.join(ROOT, e["voice"].replace("res://", ""))), float(e["t"]), 0.95)
# THE DREAD (the Developer 2026-11-06: "overlay that tense track from Lyria that was used in the hive mission": BEACHHEAD's MUSIC_DREAD): over all of
# it, looped with a crossfade, dipping under the speech, out over the last seconds
music = load(os.path.join(ROOT, "audio", "music", "hl_dread.mp3"))
xf = int(2.5 * RATE)
bed = np.zeros(int(L * RATE), dtype=np.float32)
i = 0
ramp = np.linspace(0, 1, xf, dtype=np.float32)
while i < len(bed):
    m = music.copy()
    if i > 0:
        m[:xf] *= ramp
    m[-xf:] *= ramp[::-1]
    k = min(len(m), len(bed) - i)
    bed[i:i + k] += m[:k]
    i += len(music) - xf
duck = np.ones(len(bed), dtype=np.float32)
for e in D["events"]:
    if e["do"] == "voice":
        a0 = int(float(e["t"]) * RATE)
        a1 = a0 + len(load(os.path.join(ROOT, e["voice"].replace("res://", ""))))
        duck[max(a0, 0):min(a1, len(duck))] = MUSIC_UNDER
smoothing = int(0.25 * RATE)
duck = np.convolve(duck, np.ones(smoothing) / smoothing, "same").astype(np.float32)
bed *= duck * MUSIC_DB
out_n = int(3.0 * RATE)
bed[-out_n:] *= np.linspace(1, 0, out_n, dtype=np.float32)
mix[:len(bed)] += bed
fade = int(0.6 * RATE)
end = int(L * RATE)
mix[end - fade:end] *= np.linspace(1, 0, fade, dtype=np.float32)
mix[end:] = 0
mix = np.tanh(mix * 1.1) * 0.92
pcm = (mix[:end] * 32767).astype(np.int16)
import wave
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(RATE)
    w.writeframes(pcm.tobytes())
print("wrote", sys.argv[1], "%.1f s" % (len(pcm) / RATE))
