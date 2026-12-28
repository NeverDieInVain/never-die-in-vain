"""The A-10's rotaries' sound (the Developer 2026-11-06: "its a minigun but i imagine it as a BWAAAAAAAAAAA, overwhelming deafening
sound"): the ElevenLabs takes in sound-inbox/ cut and levelled. The roar: take b's steady stretch (Gemini's pick, 0.5 - 3.5 s) made a
seamless loop, a sawtooth at the gun's own rate (65 Hz, the round rate) laid under it for the chest, soft-clipped hard. Spin up and
down: levelled. Out: audio/sfx/a10_brrt.ogg, a10_spinup.ogg, a10_spindown.ogg, a10_whine.ogg. Needs ffmpeg and numpy. Run: python tools/make_a10_gatling.py
"""
import glob
import os
import subprocess
import wave

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IN = os.path.join(ROOT, "sound-inbox")
OUT = os.path.join(ROOT, "audio", "sfx")
SR = 44100
TMP = os.path.join(ROOT, ".godot", "a10_tmp.wav")


def read(pattern):
    src = sorted(glob.glob(os.path.join(IN, pattern)))[-1]
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", src, "-ar", str(SR), "-ac", "2", "-c:a", "pcm_s16le", TMP], check=True)
    with wave.open(TMP) as w:
        x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32768.0
    return x.reshape(-1, 2)


def write(x, name, q="6"):
    pcm = (np.clip(x, -1.0, 1.0) * 32767.0).astype(np.int16)
    with wave.open(TMP, "w") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", TMP, "-c:a", "libvorbis", "-q:a", q, os.path.join(OUT, name + ".ogg")], check=True)
    print(name, round(len(x) / SR, 2), "s peak", round(float(np.abs(x).max()), 3), "rms", round(float(np.sqrt((x ** 2).mean())), 3))


def norm(x, peak=0.95):
    return x * (peak / max(float(np.abs(x).max()), 1e-6))


# --- the roar: a seamless loop
x = read("a10-brrt-loop-b-*.mp3")[int(0.5 * SR):int(3.5 * SR)]
x = x / max(float(np.sqrt((x ** 2).mean())), 1e-6) * 0.25
FADE = int(0.2 * SR)
ramp = np.sqrt(np.linspace(0.0, 1.0, FADE))[:, None]
head = x[:FADE]
loop = x[FADE:].copy()
loop[-FADE:] = loop[-FADE:] * ramp[::-1] + head * ramp
n = len(loop)
# (a whole number of the gun's cycles round the loop, so the buzz never jumps at the seam)
cycles = round(65.0 * n / SR)
t = np.arange(n) / n * cycles
saw = (2.0 * (t % 1.0) - 1.0)[:, None]
loop = loop + saw * 0.16
loop = np.tanh(loop * 2.6)  # (driven into the ceiling: it never lets up)
write(norm(loop, 0.98), "a10_brrt")

# --- spin up / down
for pat, name in (("a10-spinup-*.mp3", "a10_spinup"), ("a10-spindown-*.mp3", "a10_spindown")):
    write(norm(read(pat), 0.8), name)

# --- the motors' whine (the Developer 2026-11-07: "a little electrical whine from the motors spinning the barrels"): synthesised, a
# seamless 2 s loop (whole-Hz partials), A10Guns pitches and fades it with the barrels' speed. A motor's tone and its commutator's
# harmonics, two rotors a few Hz apart for the slow beat, a thin band of hiss.
n = 2 * SR
t = np.arange(n) / SR
tone = np.zeros(n)
# (the shaft's wobble in the phase and hard saturation below: gearing with grit, not a test tone; Gemini heard a pure tone like tinnitus. Nothing near 2 kHz.)
wob = 0.9 * np.sin(2.0 * np.pi * 33.0 * t) + 0.5 * np.sin(2.0 * np.pi * 79.0 * t)
for f, a in ((620.0, 1.0), (623.0, 0.7), (1240.0, 0.4), (3720.0, 0.18), (3738.0, 0.14)):
    tone += a * np.sin(2.0 * np.pi * f * t + wob * f / 620.0)
tone = np.tanh(tone * 1.8)
rng = np.random.default_rng(7)
spec = np.fft.rfft(rng.standard_normal(n))
fr = np.fft.rfftfreq(n, 1.0 / SR)
spec *= np.exp(-(((fr - 3700.0) / 900.0) ** 2))
hiss = np.fft.irfft(spec, n)
tone = tone / np.abs(tone).max() + hiss / np.abs(hiss).max() * 0.3
tone = tone * (1.0 + 0.06 * np.sin(2.0 * np.pi * 11.0 * t))  # (the barrels' turn in it)
write(norm(np.stack([tone, np.roll(tone, 37)], axis=1).astype(np.float32), 0.8), "a10_whine")
os.remove(TMP)
