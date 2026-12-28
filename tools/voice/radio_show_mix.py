"""Beta Late Than Never: a whole episode from one script.
    python tools/voice/radio_show_mix.py split <show.txt>     writes one segment json per [section], for tools/voice/radio_show.py
    python tools/voice/radio_show_mix.py mix <show.json>      joins the running order into one broadcast
show.json: {"order": ["seg02.wav" | {"music": "x.mp3", "start": s, "seconds": s, "fade": s, "gain_db": d}, ...], "out": "show01"}
Paths are relative to the show.json. Speech keeps its segment level; a light shortwave hiss and a gentle band go on the whole mix."""
import json
import os
import re
import subprocess
import sys
import tempfile

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SR = 24000
MAY = {"voice": "Radio (Zoey)", "stability": 0.5, "similarity": 0.25, "phone": False,
       "tags": "[smooth, velvety late-night radio voice] [rich, sustained tone through the ends of sentences] [sexy, slow smile] [sharp and teasing]"}


def caller(voice, tags):
    return {"voice": voice, "stability": 0.5, "similarity": 0.75, "phone": True, "tags": "[American accent] " + tags}


def advert(voice, tags):
    return {"voice": voice, "stability": 0.5, "similarity": 0.75, "phone": False, "tags": "[American accent] " + tags}


CAST = {
    "MAY": MAY,
    "ANNOUNCER": advert("Hero (Noku)", "[booming, wildly cheerful old-time radio commercial]"),
    "ANNOUNCER2": advert("Brian", "[deep, calm, reassuring government announcement, faintly menacing]"),
    "MARVIN": caller("Will", "[sweet, hopeful, a bit dim, on the phone]"),
    "KYLE": caller("Liam", "[young man in his twenties, nervous and embarrassed, on the phone]"),
    "WALT": caller("Harry", "[frantic, out of breath, paranoid, talking fast on the phone]"),
    "BOB": caller("Eric", "[perfectly calm, flat, polite, on the phone]"),
    "DARLENE": caller("Jessica", "[Texan, outraged, thrilled to be outraged, on the phone]"),
    "TULL": caller("Roger", "[Texan pastor, smooth and slowly sweating, on the phone]"),
    "NORMAN": caller("Adam", "[stiff, reading badly from a script, trying to sound casual, on the phone]"),
    "PHIL": caller("Hero (Clive)", "[cheerful, oblivious, on the phone]"),
    "GERALD": caller("Radio (Gerald)", "[nasal, fussy, pompous, easily flustered, on the phone]"),
    "MOTHER": caller("Radio (Mother)", "[very old lady, sharp and unimpressed, on the phone extension]"),
    "TAPE": {"voice": "Radio (Husband)", "stability": 0.5, "similarity": 0.75, "phone": False, "tape": True, "tags": "[American accent] [bored, flat, mumbling to himself, wandering around the house]"},
    "WIFE": advert("Laura", "[chirpy housewife in a radio testimonial, cheerfully annoyed]"),
}


def split(path):
    base = os.path.dirname(path)
    section, lines, names = None, [], []

    def flush():
        if not section:
            return
        used = {s for s, _ in lines if s != "FX"}
        with open(os.path.join(base, section + ".json"), "w", encoding="utf8") as f:
            json.dump({"_doc": "From " + os.path.basename(path), "speakers": {s: CAST[s] for s in CAST if s in used}, "lines": lines},
                      f, ensure_ascii=False, indent=1)
        names.append(section)

    for raw in open(path, encoding="utf8"):
        t = raw.strip()
        if not t or t.startswith("#"):
            continue
        if t.startswith("["):
            flush()
            section, lines = t.strip("[]"), []
        elif t.startswith("{"):
            lines.append(["FX", t.strip("{}")])
        else:
            sp, text = t.split(": ", 1)
            lines.append([sp, text[:-2] if text.endswith("--") else text])
    flush()
    print(" ".join(names))


def to_wav(path, start, seconds):
    out = tempfile.mktemp(suffix=".wav")
    cmd = ["ffmpeg", "-y", "-loglevel", "error", "-ss", str(start), "-i", path]
    if seconds:
        cmd += ["-t", str(seconds)]
    subprocess.run(cmd + ["-ac", "1", "-ar", str(SR), out], check=True)
    _, x = wavfile.read(out)
    os.remove(out)
    return x.astype(np.float64) / 32768


def mix(path):
    base = os.path.dirname(path)
    show = json.load(open(path, encoding="utf8"))
    parts = []
    for item in show["order"]:
        if isinstance(item, str):
            parts += [to_wav(os.path.join(base, item), 0, 0), np.zeros(int(SR * 0.45))]
            continue
        x = to_wav(os.path.join(base, item["music"]), item.get("start", 0), item.get("seconds", 0))
        rms = np.sqrt(np.mean(x * x)) + 1e-9
        x = x * 10 ** ((-22 + item.get("gain_db", 0)) / 20) / rms
        fade = int(SR * item.get("fade", 1.5))
        x[-fade:] *= np.linspace(1, 0, fade)
        x[:int(SR * 0.05)] *= np.linspace(0, 1, int(SR * 0.05))
        parts += [x, np.zeros(int(SR * 0.45))]
    y = np.concatenate(parts)
    y = sosfilt(butter(2, [70, 9500], "bandpass", fs=SR, output="sos"), y)
    rng = np.random.default_rng(1998)
    hiss = sosfilt(butter(2, [800, 7000], "bandpass", fs=SR, output="sos"), rng.standard_normal(len(y)))
    y = y + hiss / np.sqrt(np.mean(hiss * hiss)) * 10 ** (-56 / 20)
    y = np.clip(y, -0.97, 0.97)
    out = os.path.join(base, show["out"] + ".wav")
    wavfile.write(out, SR, (y * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", out, "-b:a", "128k", out[:-4] + ".mp3"], check=True)
    print(f"{len(y) / SR / 60:.1f} min, {out}")


{"split": split, "mix": mix}[sys.argv[1]](sys.argv[2])
