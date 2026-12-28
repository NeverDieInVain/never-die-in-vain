"""Repack approved ElevenLabs takes. Offline only. Run from the Godot project root."""
from pathlib import Path
import json
import struct
import numpy as np
import soundfile as sf
from scipy import signal

HZ = 32000
source = Path("sound-inbox/sfx_gen")
spec = json.loads(Path(__file__).with_name("spire_cues.json").read_text())
out = Path("data/zones/hive_spire_audio.bin")


def take(name):
    seconds, loop, _ = spec[name]
    x, sr = sf.read(source / f"black_marrow_{name}_1.mp3", always_2d=True)
    x = signal.resample_poly(x.mean(axis=1), HZ, sr)
    x = signal.sosfilt(signal.butter(2, 32, fs=HZ, btype="highpass", output="sos"), x)
    if loop:
        # Overlap tail and head, then keep the animation period exact.
        n = int(HZ * (.078 if seconds <= 4 else .235))
        w = np.linspace(0, np.pi*.5, n)
        x[:n] = x[:n]*np.sin(w) + x[-n:]*np.cos(w)
        x = signal.resample(x[:-n], int(seconds * HZ))
    else:
        if name == "bite":
            x = x[int(.677*HZ):int(1.23*HZ)]
        x[:160] *= np.linspace(0, 1, 160)
        x[-2400:] *= np.linspace(1, 0, 2400)
    rms = np.sqrt(np.mean(x*x))
    return np.tanh(x * min(.119/rms, .54/np.quantile(abs(x), .997)))


def bake():
    clips = {k: take(k) for k in spec}
    # Tooth contact is at phase .028. The bite transient is .233 s into the trimmed take.
    impact = clips.pop("bite")
    press = clips["grind"]
    t = np.arange(len(press))/HZ
    press *= .31 + .67*np.exp(-((t-3.5)/.56)**2) + .45*np.exp(-((t-.29)/.56)**2)
    press += np.roll(np.pad(impact, (0, len(press)-len(impact))), int(-.121*HZ))*1.45
    clips["grind"] = np.tanh(press)
    # Pressure escapes as the opening reaches its widest point.
    clips["seal"] = np.pad(clips["seal"], (int(.34*HZ), 0))
    with out.open("wb") as f:
        f.write(struct.pack("<4sII", b"HSA1", HZ, len(clips)))
        for key, x in clips.items():
            f.write(struct.pack("<BBI", len(key), spec[key][1], len(x)))
            f.write(key.encode("ascii"))
            f.write(np.round(x*30900).astype("<i2").tobytes())
    print(out, len(clips), "streams", out.stat().st_size, "bytes")


if __name__ == "__main__":
    bake()
