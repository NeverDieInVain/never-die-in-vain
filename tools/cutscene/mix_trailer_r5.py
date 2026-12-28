"""The BEACHHEAD trailer's soundtrack, round 5, mixed offline (a --write-movie run in a muted window records no audio).

The Developer 2026-11-07: "include the sounds of battle as well its too quiet overall, gunshots, background barks over the
radio, only quieten it for the flashback dialogue". Three buses:
  music   the track, LOUD, spliced at 2:49.3 back to the swell's downbeat at 2:10.41 (the second swell)
  battle  every sound gen_trailer.py listed (data/cutscenes/trailer/sfx_r5.json): the line's rifles and pintles round by
          round, the shells and blasts, the lasers, the swords, the Destroyers, the radio barks and the girls' cries,
          each as loud as its distance from the camera says (the camera and the actors from the cutscene's own keys,
          straight lines between them: near enough for a level); a battle bed under it all. Ducked a few dB under a
          spoken line, and down to a distant rumble in the flashback (FB).
  voices  the cast's lines (data/cutscenes/trailer/script.json), on top.
Then a limiter and loudness to -14 LUFS, and the picture and the mix into the .mp4.

    python tools/cutscene/mix_trailer_r5.py <raw.avi> <out.mp4>
"""
import json
import math
import os
import random
import subprocess
import sys

import numpy as np

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SR = 48000
LENGTH = 210.0
SPLICE, BACK_TO = 169.3, 130.41
N = int(LENGTH * SR)
rnd = random.Random(11)
_cache = {}


def load(path, af=None):
    """A sound file as float32 stereo at SR (cached)."""
    k = (path, af)
    if k not in _cache:
        cmd = ["ffmpeg", "-v", "error", "-i", path]
        if af:
            cmd += ["-af", af]
        cmd += ["-f", "f32le", "-ac", "2", "-ar", str(SR), "-"]
        raw = subprocess.run(cmd, check=True, capture_output=True).stdout
        _cache[k] = np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).copy()
    return _cache[k]


def add(bus, x, t, gain):
    i = int(t * SR)
    if i >= N or gain <= 0.0:
        return
    j = min(N, i + len(x))
    if j > i:
        bus[i:j] += x[: j - i] * gain


def db(v):
    return 10.0 ** (v / 20.0)


# --- Where things are (the cutscene's keys, linear between them) ------------------------------------------------------
cs = json.load(open(os.path.join(ROOT, "data/cutscenes/trailer_beachhead.json"), encoding="utf8"))
ACT = {a["id"]: a for a in cs["actors"]}


def _keys_at(keys, t):
    if t <= keys[0]["t"]:
        return keys[0]["at"], 0
    for i in range(len(keys) - 1):
        a, b = keys[i], keys[i + 1]
        if a["t"] <= t <= b["t"]:
            u = 0.0 if b["t"] <= a["t"] else (t - a["t"]) / (b["t"] - a["t"])
            return [a["at"][j] + (b["at"][j] - a["at"][j]) * u for j in range(3)], i
    return keys[-1]["at"], len(keys) - 1


def _yaw(keys, t, i):
    y = None
    for k in keys[: i + 1]:
        if k.get("face") == "yaw" or "yaw" in k:
            y = k.get("yaw", y)
        if k.get("face") == "path":
            y = None
    if y is not None:
        return math.radians(y)
    p0, _ = _keys_at(keys, t - 0.2)
    p1, _ = _keys_at(keys, t + 0.2)
    dx, dz = p1[0] - p0[0], p1[2] - p0[2]
    if abs(dx) + abs(dz) < 1e-3:
        return 0.0
    return math.atan2(-dx, -dz)


def point(p, t):
    if p is None:
        return None
    if isinstance(p, list):
        return p
    if isinstance(p, str):
        p = {"actor": p, "offset": [0, 0, 0]}
    a = ACT.get(p["actor"])
    if a is None:
        return None
    pos, i = _keys_at(a["keys"], t)
    off = p.get("offset", [0, 0, 0])
    y = _yaw(a["keys"], t, i)
    fx, fz = -math.sin(y), -math.cos(y)
    rx, rz = math.cos(y), -math.sin(y)
    return [pos[0] + rx * off[0] - fx * off[2], pos[1] + off[1], pos[2] + rz * off[0] - fz * off[2]]


CAM = cs["camera"]


def cam_at(t):
    for i in range(len(CAM) - 1):
        a, b = CAM[i], CAM[i + 1]
        if a["t"] <= t < b["t"] and not b.get("cut"):
            u = (t - a["t"]) / max(b["t"] - a["t"], 1e-3)
            pa, pb = point(a["at"], t), point(b["at"], t)
            return [pa[j] + (pb[j] - pa[j]) * u for j in range(3)]
    best = max((c for c in CAM if c["t"] <= t), key=lambda c: c["t"], default=CAM[0])
    return point(best["at"], t)


def att(at, t):
    """dB for a source's distance from the camera: full within 60 m, -6 dB per doubling, at most -22."""
    p = point(at, t)
    c = cam_at(t)
    if p is None or c is None:
        return 0.0
    d = math.dist(p, c)
    return -min(22.0, 20.0 * math.log10(max(d, 60.0) / 60.0))


# --- The battle bus ---------------------------------------------------------------------------------------------------
SFX = json.load(open(os.path.join(ROOT, "data/cutscenes/trailer/sfx_r5.json"), encoding="utf8"))
FB = SFX["fb"]
battle = np.zeros((N, 2), np.float32)
RADIO = "highpass=f=320,lowpass=f=3400,acompressor=threshold=-20dB:ratio=4,volume=1.4"


def sfx_file(name, n):
    if name.startswith("vo:"):
        vid = name[3:]
        sub = "barks/" if vid.startswith("bark_") else ""
        return os.path.join(ROOT, f"assets/cutscenes/trailer/vo/{sub}{vid}.ogg")
    base = os.path.join(ROOT, "audio/sfx", f"{name}_{rnd.randint(1, n)}" if n else name)
    for ext in (".wav", ".ogg", ".mp3"):
        if os.path.exists(base + ext):
            return base + ext
    return None


def static(secs):
    k = int(secs * SR)
    x = np.random.default_rng(5).standard_normal((k, 2)).astype(np.float32) * 0.18
    env = np.exp(-np.linspace(0, 3.0, k))[:, None].astype(np.float32)
    x[:, 1] = x[:, 0]
    return x * env


missing = set()
for s in SFX["sfx"]:
    t, name = s["t"], s["name"]
    g = s["db"] + (att(s["at"], t) if s.get("at") is not None else 0.0)
    if name == "static":
        add(battle, static(s["dur"] or 1.5), t, db(g))
        continue
    f = sfx_file(name, s.get("n"))
    if f is None:
        missing.add(name)
        continue
    af = RADIO if s.get("radio") and not name.startswith("vo:bark") and not name.startswith("rf_") else None
    if name.startswith("vo:r5_") and not s.get("radio"):
        g += 4.0  # (the cries: up front, like the lines)
    if name in ("ar_shot", "ac36_shot") and s.get("dur"):
        # A burst: a round every 1 / rate s (the line's rifles ~9 a second, the pintles faster), each a random take.
        step = 0.075 if name == "ac36_shot" else 0.11
        for k in range(int(s["dur"] / step)):
            add(battle, load(sfx_file(name, s.get("n"))), t + k * step + rnd.uniform(-0.01, 0.01), db(g - 2.0 + rnd.uniform(-1.5, 1.5)))
        continue
    x = load(f, af)
    if s.get("dur"):
        k = int(s["dur"] * SR)
        if len(x) < k:
            x = np.tile(x, (k // max(len(x), 1) + 1, 1))
        x = x[:k].copy()
        fo = min(int(0.03 * SR), len(x))
        if fo:
            x[-fo:] *= np.linspace(1, 0, fo, dtype=np.float32)[:, None]
    add(battle, x, t, db(g))
if missing:
    print("missing sounds:", sorted(missing))
bed = load(os.path.join(ROOT, "audio/sfx/def_battle_loop.ogg"))
bed = np.tile(bed, (N // len(bed) + 1, 1))[:N]
battle += bed * db(-5.0)
herd = load(os.path.join(ROOT, "audio/sfx/d_herd_far_loop.wav"))
herd = np.tile(herd, (N // len(herd) + 1, 1))[:N]
battle += herd * db(-16.0)

# --- The voices -------------------------------------------------------------------------------------------------------
d = json.load(open(os.path.join(ROOT, "data/cutscenes/trailer/script.json"), encoding="utf8"))
voices = np.zeros((N, 2), np.float32)
for l in d["lines"]:
    add(voices, load(os.path.join(ROOT, f"assets/cutscenes/trailer/vo/{l['id']}.ogg")), l["t"] + 0.2, 1.9)

# The flashback: the battle a distant rumble (a slow low-pass would be nicer; a level and a fade do the job).
env = np.ones(N, np.float32)
a0, a1 = int(FB[0] * SR), int(FB[1] * SR)
ramp = int(0.6 * SR)
env[a0:a1] = db(-20.0)
env[a0:a0 + ramp] = np.linspace(1.0, db(-20.0), ramp)
env[a1 - ramp:a1] = np.linspace(db(-20.0), 1.0, ramp)
# Under a spoken line: the battle down ~6 dB (the voices' envelope, 400 ms release).
v = np.abs(voices).max(axis=1)
hop = 480
blk = v[: (N // hop) * hop].reshape(-1, hop).max(axis=1)
sm = np.zeros_like(blk)
acc = 0.0
for i, b in enumerate(blk):
    acc = b if b > acc else acc * 0.95
    sm[i] = acc
duck = 1.0 / (1.0 + 3.0 * np.clip(sm / 0.3, 0, 1))
duck = np.repeat(duck, hop)
duck = np.pad(duck, (0, N - len(duck)), constant_values=1.0)
battle *= (env * np.maximum(duck, db(-6.0)))[:, None]

# --- The music --------------------------------------------------------------------------------------------------------
mp = os.path.join(ROOT, "assets/cutscenes/music/fighting_for_those_we_love.mp3")
m = load(mp)
ma = m[: int((SPLICE + 0.05) * SR)]
mb = m[int((BACK_TO - 0.05) * SR):]
xf = int(0.05 * SR)
w = np.linspace(0, 1, xf, dtype=np.float32)[:, None]
music = np.concatenate([ma[:-xf], ma[-xf:] * (1 - w) + mb[:xf] * w, mb[xf:]])[:N]
music = np.pad(music, ((0, max(0, N - len(music))), (0, 0)))
fo = int(6 * SR)
music[N - fo:] *= np.linspace(1, 0, fo, dtype=np.float32)[:, None]
music *= np.maximum(duck, db(-3.0))[:, None]  # (a gentle duck under a line: the music stays loud)

mix = music * db(-1.0) + battle * 0.95 + voices  # (Gemini 2026-11-08: the battle +5 dB, the music -1)
out_wav = os.path.splitext(sys.argv[2])[0] + "_mix_raw.wav"
mix_wav = os.path.splitext(sys.argv[2])[0] + "_mix.wav"
pk = float(np.abs(mix).max())
subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "f32le", "-ac", "2", "-ar", str(SR), "-i", "-", out_wav],
               input=(mix / max(pk, 1.0) * 0.98).astype(np.float32).tobytes(), check=True)
subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", out_wav, "-af", "alimiter=limit=0.9:level=false,loudnorm=I=-14:TP=-1.0:LRA=11",
                "-ar", str(SR), mix_wav], check=True)
print("peak before limiting", round(pk, 2))
raw, out = sys.argv[1], sys.argv[2]
if raw != "-":
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", raw, "-i", mix_wav, "-map", "0:v", "-map", "1:a", "-c:v", "libx264", "-preset", "slow",
                    "-crf", "18", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-shortest", "-movflags", "+faststart", out], check=True)
    print("wrote", out)
else:
    print("wrote", mix_wav)
