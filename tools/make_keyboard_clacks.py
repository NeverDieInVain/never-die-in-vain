"""The cockpit keyboard's clacks (the Developer 2026-11-09: "add some clakity typing sound effects"): cut from an ElevenLabs recording of separate
key presses (sound-inbox/keyboard-clacks-20261109163259.mp3) into audio/sfx/sw_keyclack_1..N.wav, the takes Sfx.play("sw_keyclack") picks from.

Run (numpy, ffmpeg on PATH or FFMPEG=<path>): python tools/make_keyboard_clacks.py
"""
import glob
import os
import subprocess
import wave

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "sound-inbox", "keyboard-clacks-20261109163259.mp3")
OUT = os.path.join(ROOT, "audio", "sfx", "sw_keyclack_%d.wav")
RATE = 44100
TAKES = 8
LEN = 0.14  # seconds kept after each onset

raw = subprocess.run([os.environ.get("FFMPEG", "ffmpeg"), "-v", "error", "-i", SRC, "-f", "s16le", "-ac", "1", "-ar", str(RATE), "-"], capture_output=True, check=True).stdout
x = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
hop = int(RATE * 0.002)
env = np.array([np.abs(x[i:i + hop]).max() for i in range(0, len(x) - hop, hop)])
limit = env.max() * 0.18
onsets = []
i = 0
gap = int(0.09 * RATE / hop)
while i < len(env):
    if env[i] > limit:
        onsets.append(i * hop)
        i += gap
    else:
        i += 1
print("KEYCLACK %.1f s, %d onsets" % (len(x) / RATE, len(onsets)))
# the strongest clean ones: each with quiet before it, so no two keys in one take
scored = []
for o in onsets:
    pre = np.abs(x[max(0, o - int(0.03 * RATE)):max(0, o - int(0.004 * RATE))])
    seg = x[o:o + int(LEN * RATE)]
    if len(seg) < int(LEN * RATE) or (len(pre) and pre.max() > limit * 0.5):
        continue
    scored.append((float(np.abs(seg).max()), o))
scored.sort(reverse=True)
chosen = sorted(o for _, o in scored[:TAKES])
for f in glob.glob(OUT.replace("%d", "*")):
    os.remove(f)
for n, o in enumerate(chosen, 1):
    a = max(0, o - int(0.002 * RATE))
    seg = x[a:o + int(LEN * RATE)].copy()
    seg /= max(np.abs(seg).max(), 1e-6)
    seg = np.tanh(seg * 4.0) / np.tanh(4.0) * 0.95  # (driven: a short tick has little energy of its own and was lost under the cockpit's hum)
    fade = np.linspace(1.0, 0.0, int(0.05 * RATE))
    seg[-len(fade):] *= fade
    seg[:40] *= np.linspace(0.0, 1.0, 40)
    with wave.open(OUT % n, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((np.clip(seg, -1.0, 1.0) * 32767.0).astype(np.int16).tobytes())
print("KEYCLACK wrote", len(chosen))
