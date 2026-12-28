"""The 120 mm AP slug's sounds (Weapons: the pintle cannons' APFSDS rounds), as WAV takes.

  ap_cannon_1..4   the pilot's own cannon: a deep, punchy thump-crack (no boom tail: it's a
                   kinetic round, nothing explodes) and the heavy metallic clank of the action
  cannon_near/far  the same gun heard from other machines (GunAudio's "cannon" family), processed
                   for distance like the rifle's (tools/make_distant_guns.py): near keeps the crack,
                   a slapback and a faint clank; far is a dull, short report and a rolling echo
  ap_hit_1..4      the slug going into (and through) a BETA: a meaty heavy thwack, a crunch
  ap_ground_1..3   into the ground: a metal-on-rock spang, a thud, gravel pattering down
  ap_passby_1..3   another machine's slug going past close by: a supersonic crack and a tearing rush

Layers: the SFX room's ElevenLabs generations for these (ap-*.mp3: requested 2026-10-08) for the
real-world texture, under synthesized transients (N-wave crack, swept sine punch, modal metal)
that give them their weight and keep them short; plus the old rifle-bolt take (rifle_cock), pitched
down, for the action. WAV: an Ogg start costs ~0.55 ms of main thread, WAV ~0.04 ms.

Needs numpy + scipy, ffmpeg on PATH.
Usage: python tools/make_ap_cannon.py <out_dir> docs/rooms/sfx/audio
  then copy the WAVs to audio/sfx/.
"""
import glob, os, subprocess, sys, wave
import numpy as np
from scipy.signal import butter, sosfilt

SR = 48000
OUT = sys.argv[1]
SRC = sys.argv[2]
os.makedirs(OUT, exist_ok=True)


def decode(path, rate=1.0):
    """Mono float at SR; rate < 1 plays it slower and lower (resampled)."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(int(SR / rate)), "-f", "s16le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0


def src(pattern, idx=0, rate=1.0):
    files = sorted(glob.glob(os.path.join(SRC, pattern)))
    return decode(files[idx % len(files)], rate)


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
    """Trim a recording's tail: full level for `hold` s, then an exponential fade (tau s)."""
    t = np.arange(len(x)) / SR
    e = np.where(t < hold, 1.0, np.exp(-(t - hold) / tau))
    e *= np.minimum(1.0, t / max(attack, 1e-6))
    return x * e


def onset(x, thresh_db=-30.0):
    """Where a recording actually starts (its first sample within thresh_db of the peak)."""
    pk = np.max(np.abs(x)) + 1e-12
    i = np.argmax(np.abs(x) > pk * 10 ** (thresh_db / 20))
    return x[max(i - int(0.002 * SR), 0):]


def crack(rng, length=0.04, lo=900, hi=9000, nw=None):
    """The round's supersonic N-wave and a bright, fast-decaying snap."""
    n = zeros(length + 0.01)
    k = int((nw or rng.uniform(0.0007, 0.0012)) * SR)
    n[:k] = 1.0 - 2.0 * np.arange(k) / k
    t = t_axis(length)
    noise = rng.uniform(-1, 1, len(t)) * np.exp(-t / rng.uniform(0.004, 0.007))
    mix(n, noise, 0.0003, 0.8)
    n = f(f(n, "highpass", lo), "lowpass", hi)
    return n


def punch(rng, f0, f1, tau, length=0.4, drive=2.5):
    """A swept sine thump (f0 falling to f1), soft-clipped: the chest hit, short."""
    t = t_axis(length)
    fr = f1 + (f0 - f1) * np.exp(-t / 0.018)
    ph = 2 * np.pi * np.cumsum(fr) / SR
    x = np.sin(ph) * np.exp(-t / tau) * np.minimum(1.0, t / 0.0008)
    return np.tanh(x * drive) / np.tanh(drive)


def noise_burst(rng, lo, hi, tau, length=0.3):
    t = t_axis(length)
    x = rng.uniform(-1, 1, len(t)) * np.exp(-t / tau) * np.minimum(1.0, t / 0.0006)
    return f(f(x, "highpass", lo, 2), "lowpass", hi, 2)


def modal(rng, f0, ratios, taus, gains, length=0.5, click=True):
    """Struck steel: inharmonic partials with their own decays, from a short noise click."""
    t = t_axis(length)
    x = np.zeros(len(t))
    for r, tau, g in zip(ratios, taus, gains):
        fr = f0 * r * rng.uniform(0.985, 1.015)
        x += g * np.sin(2 * np.pi * fr * t + rng.uniform(0, 6.28)) * np.exp(-t / tau)
    x *= np.minimum(1.0, t / 0.0004)
    if click:
        x += 0.6 * noise_burst(rng, 1500, 9000, 0.0015, length)
    return x


def echo(out, body, rng, t0, spread, gain, lp, hp, taps=6):
    e = f(f(body, "lowpass", lp), "highpass", hp)
    for k in range(taps):
        mix(out, e, t0 + spread * k / taps + rng.uniform(0, spread / taps), gain * rng.uniform(0.5, 1.0) * (1.0 - 0.5 * k / taps) / np.sqrt(taps) * 1.6)


def finish(x, name, peak_db=-1.0, fade=0.03):
    x = f(x, "highpass", 28, 2)  # no subsonic: it only eats headroom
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


def action_clank(rng, idx, length=0.7):
    """The action cycling: the recorded bolt (two hits), pitched down to a 120 mm breech, over a
    struck-steel ring for weight."""
    out = zeros(length)
    bolt = onset(src("a-heavy-cannon-sized-rifle-bolt*.mp3", 0, rate=rng.uniform(0.62, 0.72)))
    bolt = f(bolt, "highpass", 180)
    mix(out, norm(bolt), 0.0, 0.8)
    for k, at in enumerate([0.0, rng.uniform(0.27, 0.31)]):  # (the bolt's two hits, slowed)
        m = modal(rng, rng.uniform(340, 460), [1.0, 2.71, 5.18, 8.43, 12.1], [0.09, 0.07, 0.05, 0.035, 0.02], [1.0, 0.7, 0.5, 0.35, 0.2], 0.35)
        mix(out, norm(f(m, "highpass", 250)), at, 0.55 if k == 0 else 0.4)
    return out


# --- the pilot's own cannon ---

def make_fire(i):
    rng = np.random.default_rng(100 + i)
    L = 0.95
    out = zeros(L)
    mix(out, norm(crack(rng, 0.05, 700, 10000)), 0.0, 1.2)
    mix(out, norm(punch(rng, rng.uniform(130, 160), rng.uniform(44, 52), rng.uniform(0.055, 0.075))), 0.001, 1.25)
    mix(out, norm(noise_burst(rng, 180, 2600, rng.uniform(0.018, 0.026))), 0.0015, 0.75)  # the muzzle blast
    # The recording's body, its rumble cut short (it reads as a boom if it hangs on).
    body = onset(src("ap-cannon-fire-*.mp3", i))
    body = env_gate(f(body, "highpass", 40), rng.uniform(0.05, 0.07), rng.uniform(0.06, 0.08))
    mix(out, norm(body), 0.0, 0.7)
    # A short ring of the barrel and mount right on the shot.
    ring = modal(rng, rng.uniform(560, 700), [1.0, 2.32, 3.9, 6.1], [0.06, 0.045, 0.03, 0.02], [1.0, 0.6, 0.45, 0.3], 0.25, click=False)
    mix(out, norm(f(ring, "highpass", 400)), 0.003, 0.22)
    # The action cycling the next round, a beat later.
    mix(out, action_clank(rng, i), rng.uniform(0.13, 0.17), 0.3)
    # A short slapback off the ground: weight without a tail.
    echo(out, out[: int(0.12 * SR)].copy(), rng, rng.uniform(0.07, 0.09), 0.06, 0.18, 1800, 120, 4)
    finish(np.tanh(out * 1.6) / np.tanh(1.6), "ap_cannon_%d" % (i + 1))


# --- other machines' cannon, near and far (GunAudio crossfades them by distance) ---

def make_distant(i):
    beds = [src("distant-tank-cannon-single-shot*.mp3", k) for k in range(3)]
    rng = np.random.default_rng(300 + i)
    # near: crack, punch and blast, slapback, a faint clank, a short echo bed
    L = 1.6
    out = zeros(L)
    mix(out, norm(crack(rng, 0.045, 900, 8000)), 0.0, 1.0)
    mix(out, norm(punch(rng, rng.uniform(110, 130), rng.uniform(46, 54), rng.uniform(0.06, 0.08))), 0.003, 1.0)
    mix(out, norm(noise_burst(rng, 160, 2000, rng.uniform(0.03, 0.04))), 0.004, 0.75)
    mix(out, f(action_clank(rng, i), "lowpass", 3500), rng.uniform(0.14, 0.18), 0.12)
    body = out[: int(0.25 * SR)].copy()
    echo(out, body, rng, rng.uniform(0.12, 0.16), 0.18, 0.3, 2000, 100)
    echo(out, body, rng, rng.uniform(0.38, 0.46), 0.4, 0.16, 1000, 70, 8)
    bed = env_gate(f(f(norm(onset(beds[i % 3])), "lowpass", 2000), "highpass", 80), 0.15, 0.3)
    mix(out, bed, 0.02, 0.18)
    finish(out, "cannon_near_%d" % (i + 1))
    # far: the crack dulled and softened, a short dull report, a rolling echo
    L = 1.9
    out = zeros(L)
    c = f(crack(rng, 0.04, 900, 4000), "lowpass", 3500)
    c[: int(0.004 * SR)] *= np.linspace(0, 1, int(0.004 * SR))
    mix(out, norm(c), 0.0, 0.7)
    mix(out, norm(punch(rng, rng.uniform(80, 95), rng.uniform(40, 46), rng.uniform(0.08, 0.11), 0.5, 1.5)), rng.uniform(0.015, 0.03), 1.0)
    mix(out, norm(noise_burst(rng, 120, 900, rng.uniform(0.05, 0.07), 0.5)), rng.uniform(0.015, 0.03), 0.6)
    body = out[: int(0.4 * SR)].copy()
    echo(out, body, rng, rng.uniform(0.2, 0.27), 0.35, 0.3, 1300, 110, 8)
    echo(out, body, rng, rng.uniform(0.55, 0.7), 0.6, 0.18, 750, 80, 8)
    bed = env_gate(f(f(norm(onset(beds[(i + 1) % 3])), "lowpass", 1400), "highpass", 80), 0.25, 0.45)
    mix(out, bed, 0.03, 0.35)
    finish(out, "cannon_far_%d" % (i + 1))


# --- impacts ---

def make_hit(i):
    rng = np.random.default_rng(500 + i)
    L = 0.6
    out = zeros(L)
    meat = [onset(src("ap-slug-flesh-a*.mp3")), onset(src("ap-slug-flesh-c*.mp3"))][i % 2]
    mix(out, norm(env_gate(f(meat, "highpass", 45), 0.08, 0.08)), 0.0, 0.9)
    crunch = onset(src("ap-slug-flesh-b*.mp3"))
    mix(out, norm(f(crunch, "highpass", 600)), rng.uniform(0.0, 0.006), 0.5)
    mix(out, norm(punch(rng, rng.uniform(110, 140), rng.uniform(55, 70), rng.uniform(0.035, 0.05), 0.3, 2.0)), 0.0, 0.9)  # the thwack's weight
    mix(out, norm(noise_burst(rng, 250, 1600, rng.uniform(0.02, 0.03))), 0.0, 0.55)  # the wet slap
    # Bone and shell cracking: a few sharp grains over the first 60 ms.
    for k in range(rng.integers(4, 8)):
        mix(out, norm(noise_burst(rng, 1800, 7000, 0.0012, 0.02)), rng.uniform(0.002, 0.06), rng.uniform(0.15, 0.35))
    finish(np.tanh(out * 1.4) / np.tanh(1.4), "ap_hit_%d" % (i + 1))


def make_ground(i):
    rng = np.random.default_rng(700 + i)
    L = 0.9
    out = zeros(L)
    a = onset(src("ap-slug-ground-a*.mp3"))
    b = onset(src("ap-slug-ground-b*.mp3"))
    mix(out, norm(env_gate(f(a, "highpass", 60), 0.25, 0.2)), 0.0, 0.65)
    mix(out, norm(env_gate(f(b, "highpass", 45), 0.08, 0.1)), 0.0, 0.5)
    # The spang: hard steel on rock, ringing high and dropping a little as it glances.
    t = t_axis(0.25)
    sp = np.zeros(len(t))
    for fr, tau, g in [(rng.uniform(2100, 2600), 0.06, 1.0), (rng.uniform(3300, 3900), 0.045, 0.7), (rng.uniform(5200, 6000), 0.03, 0.45)]:
        sp += g * np.sin(2 * np.pi * np.cumsum(fr * (1.0 - 0.06 * t / 0.25)) / SR) * np.exp(-t / tau)
    sp += noise_burst(rng, 2000, 9000, 0.002, 0.25)
    mix(out, norm(sp), 0.0, 0.5)
    mix(out, norm(punch(rng, 120, 50, 0.045, 0.3, 2.0)), 0.0, 0.7)  # the thud into the earth
    # Gravel and dirt pattering down.
    for k in range(rng.integers(10, 16)):
        mix(out, norm(noise_burst(rng, 900, 5000, rng.uniform(0.002, 0.005), 0.03)), rng.uniform(0.12, 0.7), rng.uniform(0.04, 0.12))
    finish(out, "ap_ground_%d" % (i + 1))


def make_passby(i):
    rng = np.random.default_rng(900 + i)
    L = 0.7
    out = zeros(L)
    mix(out, norm(crack(rng, 0.03, 1200, 11000, rng.uniform(0.0004, 0.0007))), 0.0, 1.0)
    # The tearing rush: noise through a band sweeping down (the Doppler drop), swelling and gone.
    t = t_axis(0.5)
    x = rng.uniform(-1, 1, len(t))
    y = np.zeros(len(t))
    seg = int(0.01 * SR)
    for s in range(0, len(t), seg):
        fc = 3200 * np.exp(-t[s] / 0.12) + 500
        y[s:s + seg] = f(x[max(s - 400, 0):s + seg], "bandpass", [fc * 0.6, min(fc * 1.6, 20000)], 1)[-len(y[s:s + seg]):]
    y *= np.minimum(1.0, t / 0.01) * np.exp(-t / 0.09)
    mix(out, norm(y), 0.002, 0.7)
    rec = onset(src("ap-slug-passby-*.mp3", i))
    mix(out, norm(env_gate(f(rec, "highpass", 80), 0.15, 0.1)), 0.0, 0.5)
    finish(out, "ap_passby_%d" % (i + 1))


for i in range(4):
    make_fire(i)
    make_hit(i)
for i in range(3):
    make_distant(i)
    make_ground(i)
    make_passby(i)
