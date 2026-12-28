"""Distant-gunfire takes for OTHER machines' guns (wingmen, other players).

Layers (all mono, 48 kHz):
  crack    - the round's supersonic N-wave + a bright noise snap (1-6 kHz presence)
  report   - the muzzle blast: a short mid noise burst + a low thump
  slapback - the crack/report reflected off terrain, low-passed, 100-400 ms later
  tail     - a rolling echo bed, taken from the SFX-room 'distant shot' generations
Writes WAVs; ffmpeg encodes to ogg.
Usage: python tools/make_distant_guns.py <out_dir> docs/rooms/sfx/audio
  then copy <out>/ar_near_1.wav etc. to audio/sfx/ (WAV, not Ogg: an Ogg start costs ~0.55 ms of main thread per shot)
"""
import array, math, random, subprocess, sys, wave, os

SR = 48000
OUT = sys.argv[1]
SRC = sys.argv[2]  # dir with SFX-room mp3s


def zeros(sec):
    return [0.0] * int(sec * SR)


class Biquad:
    def __init__(self, kind, f, q=0.707, gain_db=0.0):
        w = 2 * math.pi * f / SR
        c, s = math.cos(w), math.sin(w)
        al = s / (2 * q)
        A = 10 ** (gain_db / 40)
        if kind == "lp":
            b0, b1, b2 = (1 - c) / 2, 1 - c, (1 - c) / 2
            a0, a1, a2 = 1 + al, -2 * c, 1 - al
        elif kind == "hp":
            b0, b1, b2 = (1 + c) / 2, -(1 + c), (1 + c) / 2
            a0, a1, a2 = 1 + al, -2 * c, 1 - al
        elif kind == "peak":
            b0, b1, b2 = 1 + al * A, -2 * c, 1 - al * A
            a0, a1, a2 = 1 + al / A, -2 * c, 1 - al / A
        self.b = (b0 / a0, b1 / a0, b2 / a0)
        self.a = (a1 / a0, a2 / a0)

    def run(self, x):
        b0, b1, b2 = self.b
        a1, a2 = self.a
        x1 = x2 = y1 = y2 = 0.0
        y = [0.0] * len(x)
        for i, v in enumerate(x):
            o = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2, x1, y2, y1 = x1, v, y1, o
            y[i] = o
        return y


def filt(x, *specs):
    for s in specs:
        x = Biquad(*s).run(x)
    return x


def mix(dst, src, at=0.0, gain=1.0):
    o = int(at * SR)
    for i, v in enumerate(src):
        j = o + i
        if j >= len(dst):
            break
        dst[j] += v * gain
    return dst


def peak(x):
    return max(abs(v) for v in x) or 1.0


def norm(x, db=0.0):
    g = 10 ** (db / 20) / peak(x)
    return [v * g for v in x]


def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "s16le", "-"], capture_output=True).stdout
    a = array.array("h")
    a.frombytes(raw)
    return [v / 32768.0 for v in a]


def crack(rng, bright, length=0.03):
    """N-wave (the round going past) then a decaying bright snap."""
    n = zeros(length + 0.01)
    nw = rng.uniform(0.0006, 0.0011)  # N-wave duration
    k = int(nw * SR)
    for i in range(k):
        n[i] = 1.0 - 2.0 * i / k
    noise = [rng.uniform(-1, 1) * math.exp(-i / (SR * rng.uniform(0.004, 0.007))) for i in range(int(length * SR))]
    mix(n, noise, 0.0003, 0.8)
    lo = 900 if bright else 1300
    hi = 8000 if bright else 6000
    return filt(n, ("hp", lo), ("hp", lo), ("lp", hi), ("peak", rng.uniform(2400, 3600), 1.2, 6.0))


def report(rng, tau, lp, thump_hz, thump_gain, length=0.35):
    r = [rng.uniform(-1, 1) * math.exp(-i / (SR * tau)) * min(1.0, i / (SR * 0.0015)) for i in range(int(length * SR))]
    r = filt(r, ("lp", lp), ("lp", lp), ("hp", 120))
    th = []
    ph = 0.0
    for i in range(int(length * SR)):
        t = i / SR
        f = thump_hz * (1.0 + 0.8 * math.exp(-t / 0.015))
        ph += 2 * math.pi * f / SR
        th.append(math.sin(ph) * math.exp(-t / 0.07) * thump_gain)
    return [a + b for a, b in zip(norm(r), th)]


def tail_bed(src, rng, length, lp, fade_in=0.02):
    t = norm(src)
    t = t[: int(length * SR)]
    t = filt(t, ("lp", lp), ("hp", 80))
    n = len(t)
    for i in range(n):
        x = i / n
        t[i] *= min(1.0, i / (SR * fade_in)) * (1.0 - x) ** 1.5
    return t


def echo(out, body, rng, t0, spread, gain, lp, hp, taps=6):
    """A diffuse reflection: several low-passed taps smeared over `spread` seconds."""
    e = filt(body, ("lp", lp), ("hp", hp))
    for k in range(taps):
        mix(out, e, t0 + spread * k / taps + rng.uniform(0, spread / taps), gain * rng.uniform(0.5, 1.0) * (1.0 - 0.5 * k / taps) / math.sqrt(taps) * 1.6)


def soften(x, ms):
    n = int(ms * SR / 1000)
    for i in range(min(n, len(x))):
        x[i] *= i / n
    return x


def make(kind, idx, rng, beds):
    if kind == "ar_near":
        L = 0.9
        out = zeros(L)
        c = crack(rng, True)
        r = filt(report(rng, rng.uniform(0.026, 0.036), 2200, rng.uniform(95, 130), 0.9), ("peak", 190, 0.9, 6.0))  # (150-250 Hz punch: reads as a heavy round, not a rattle)
        mix(out, c, 0.0, 1.4)
        mix(out, r, rng.uniform(0.002, 0.005), 0.8)
        body = out[: int(0.25 * SR)]
        echo(out, body, rng, rng.uniform(0.09, 0.13), 0.12, 0.3, 2400, 150)
        echo(out, body, rng, rng.uniform(0.26, 0.32), 0.25, 0.16, 1300, 120)
        mix(out, tail_bed(beds[idx % len(beds)], rng, 0.85, 2500), 0.01, 0.14)
    elif kind == "ar_far":
        L = 1.6
        out = zeros(L)
        c = filt(crack(rng, False, 0.04), ("lp", 3500), ("lp", 4500))
        c = soften(c, 1.5)
        r = filt(report(rng, rng.uniform(0.05, 0.065), 1400, rng.uniform(65, 80), 0.6, 0.5), ("peak", 170, 0.9, 5.0))
        mix(out, c, 0.0, 1.0)
        mix(out, r, rng.uniform(0.004, 0.01), 1.0)
        body = out[: int(0.3 * SR)]
        echo(out, body, rng, rng.uniform(0.15, 0.22), 0.3, 0.32, 1700, 150, 8)
        echo(out, body, rng, rng.uniform(0.45, 0.55), 0.5, 0.2, 900, 100, 8)
        mix(out, tail_bed(beds[idx % len(beds)], rng, 1.55, 1600, 0.05), 0.02, 0.4)
    elif kind == "cannon_near":
        L = 2.8
        out = zeros(L)
        c = crack(rng, True, 0.045)
        r = report(rng, rng.uniform(0.05, 0.07), 1800, rng.uniform(45, 55), 1.0, 0.7)
        mix(out, c, 0.0, 1.0)
        mix(out, r, 0.004, 1.0)
        body = out[: int(0.4 * SR)]
        echo(out, body, rng, rng.uniform(0.13, 0.18), 0.2, 0.3, 2000, 100)
        echo(out, body, rng, rng.uniform(0.4, 0.5), 0.6, 0.2, 1000, 60, 8)
        mix(out, tail_bed(beds[idx % len(beds)], rng, 2.0, 2200), 0.02, 0.35)
        mix(out, tail_bed(beds[(idx + 1) % len(beds)], rng, 1.6, 900, 0.3), 1.1, 0.25)
    else:  # cannon_far
        L = 2.0
        out = zeros(L)
        c = soften(filt(crack(rng, False, 0.04), ("lp", 4000)), 5)
        r = report(rng, rng.uniform(0.08, 0.11), 900, rng.uniform(38, 46), 1.0, 0.9)
        mix(out, c, 0.0, 0.8)
        mix(out, r, rng.uniform(0.02, 0.04), 1.0)
        body = out[: int(0.5 * SR)]
        mix(out, filt(body, ("lp", 1400), ("hp", 120)), rng.uniform(0.2, 0.28), 0.32)
        mix(out, filt(body, ("lp", 800), ("hp", 80)), rng.uniform(0.5, 0.65), 0.22)
        mix(out, tail_bed(beds[idx % len(beds)], rng, 1.95, 1500, 0.08), 0.03, 0.5)
    out = norm(out, -1.0)
    n = len(out)
    fo = int(0.04 * SR)
    for i in range(fo):
        out[n - fo + i] *= 1.0 - i / fo
    path = os.path.join(OUT, "%s_%d.wav" % (kind, idx + 1))
    a = array.array("h", [max(-32767, min(32767, int(v * 32767))) for v in out])
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(a.tobytes())
    print(path)


def bed(names):
    return [decode(os.path.join(SRC, n)) for n in names]


near_beds = bed(["distant-heavy-autocannon-single-shot-hea-20261007105815.mp3", "distant-heavy-autocannon-single-shot-hea-20261007105813.mp3", "distant-heavy-autocannon-single-shot-hea-20261007105816.mp3"])
far_beds = bed(["very-distant-heavy-autocannon-single-sho-20261007105819.mp3", "very-distant-heavy-autocannon-single-sho-20261007105821.mp3", "very-distant-heavy-autocannon-single-sho-20261007105805.mp3"])
can_beds = bed(["distant-tank-cannon-single-shot-heard-fr-20261007105825.mp3", "distant-tank-cannon-single-shot-heard-fr-20261007105804.mp3", "distant-tank-cannon-single-shot-heard-fr-20261007105823.mp3"])
for i in range(3):
    make("ar_near", i, random.Random(10 + i), near_beds)
    make("ar_far", i, random.Random(20 + i), far_beds)
    if "--old-cannon" in sys.argv:  # (the old HE cannon's takes: the 120 mm now fires AP slugs, see tools/make_ap_cannon.py)
        make("cannon_near", i, random.Random(30 + i), can_beds)
        make("cannon_far", i, random.Random(40 + i), can_beds)
