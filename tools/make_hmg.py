"""The 36 mm rifles' firing sounds (Type-18A and the rest: Weapons' arm guns, 18-26 rounds/s).

  ar_single_1..4  SEMI: one whole heavy-calibre report on its own: a sharp supersonic crack, a deep
                  chest-thumping blast, the bolt's heavy clack-clunk ~70 ms later, then a short
                  slapback and a rolling tail off the terrain (~1.8 s). Never a slice of a loop.
  ar_shot_1..6    AUTO: one round of a burst, layered per round at the gun's real rate (RifleFx):
                  crack + blast + a small clack, a tight room around it, ~0.3 s. Overlapping at
                  18 rounds/s they build the roaring body themselves (no loop bed).
  ar_stop_1..3    let go of the trigger: the burst's echo rolling away (the long reverb of a
                  burst, taken from the moment the last round's dry sound ends) and the action
                  clacking to rest. Starts at the burst's own wet level: no cut, no new shot.
  ar_near_1..3    another machine's rifle, close (GunAudio's "ar_shot" family): full bandwidth,
  ar_far_1..3     a hard slapback; far: dull, little crack, a long rolling echo.

Layers: synthesized transients (N-wave crack, swept-sine blast, saturated) for the weight and the
clean single onset, the ElevenLabs generations in sound-inbox/sfx_gen/ (hmg_single_*, hmg_clack_*:
node tools/sfx_gen.mjs, 2026-10-10) gated to their first 100 ms for real-world texture, and a
synthesized convolution reverb for the tails (so no tail ever carries a second shot).

Demos (--demo <dir>): offline mixes as the game plays them (RifleFx's voice logic, the OwnGun bus
inside the cockpit vs outside) for the Developer.

Needs numpy + scipy, ffmpeg on PATH.
Usage: python tools/make_hmg.py <out_dir> [--demo <demo_dir>]
  then copy <out>/*.wav to audio/sfx/.
"""
import glob, os, subprocess, sys, wave
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve

SR = 48000
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "sound-inbox", "sfx_gen")
RATE = 18.0  # rounds/s: Weapons' "AR 36mm"


def decode(path, rate=1.0):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(int(SR / rate)), "-f", "s16le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0


def src(pattern, idx, rate=1.0):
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


def peak(x):
    return np.max(np.abs(x)) + 1e-12


def norm(x, db=0.0):
    return x * (10 ** (db / 20) / peak(x))


def onset(x, thresh_db=-24.0):
    i = int(np.argmax(np.abs(x) > peak(x) * 10 ** (thresh_db / 20)))
    return x[max(i - int(0.001 * SR), 0):]


def gate(x, hold, tau, attack=0.0004):
    t = np.arange(len(x)) / SR
    e = np.where(t < hold, 1.0, np.exp(-(t - hold) / tau)) * np.minimum(1.0, t / attack)
    n = int((hold + tau * 7) * SR)
    return (x * e)[:n]


def fade_out(x, start, end=None):
    end = len(x) / SR if end is None else end
    t = np.arange(len(x)) / SR
    g = np.clip((end - t) / max(end - start, 1e-6), 0.0, 1.0)
    return x * g * g


# --- layers ---------------------------------------------------------------------------------

def crack(rng, gain=1.0):
    """The round going supersonic out of the brake: an N-wave and a bright snap."""
    x = zeros(0.03)
    n = int(0.0011 * SR)
    x[:n] = np.linspace(1.0, -1.0, n)
    snap = f(rng.standard_normal(len(x)), "highpass", 1400) * np.exp(-t_axis(0.03) / 0.004)
    x += snap * 0.9
    return f(x, "lowpass", 14000) * gain


def blast(rng, body_tau=0.11, low_hz=40.0):
    """The muzzle blast: mid punch, a low noise body and a swept sine thump, saturated."""
    t = t_axis(0.5)
    punch = f(rng.standard_normal(len(t)), "lowpass", 2600) * np.exp(-t / 0.016)
    body = f(rng.standard_normal(len(t)), "lowpass", 380, 4) * np.exp(-t / 0.055) * 3.0
    fr = low_hz + 75.0 * np.exp(-t / 0.022)
    ph = 2 * np.pi * np.cumsum(fr) / SR
    thump = np.sin(ph) * np.exp(-t / body_tau) * 1.6 + np.sin(2 * ph) * np.exp(-t / 0.04) * 0.35
    x = punch * 0.9 + body + thump
    x *= np.minimum(1.0, t / 0.0006)
    x = np.tanh(x * 1.6) / np.tanh(1.6)
    # The concussion under it, kept clean (unsaturated): a 70 -> ~32 Hz chest thump and a
    # low pressure rumble: what sells a 36 mm shell from a giant's gun over a big rifle.
    fs = low_hz * 0.8 + 45.0 * np.exp(-t / 0.035)
    sub = np.sin(2 * np.pi * np.cumsum(fs) / SR) * np.exp(-t / (body_tau * 1.5)) * np.minimum(1.0, t / 0.002)
    doom = f(rng.standard_normal(len(t)), "lowpass", 110, 4) * np.exp(-t / (body_tau * 1.2))
    doom *= 1.0 / (peak(doom))
    return x + sub * 1.25 + doom * 0.6


def eleven_hit(i, rate=1.0):
    """The first ~100 ms of a generated heavy-gun shot: real air and texture, no second shot."""
    x = onset(src("hmg_single_*.mp3", i, rate))
    return f(gate(x, 0.035, 0.05), "highpass", 70)


def clack(i, rate=0.85, hold=0.05, tau=0.05, heft=0.0):
    """The bolt slamming home: a heavy metallic clack-clunk. `heft` adds the mass of a big
    breech block: a low steel clunk (a damped ~110 Hz knock with a ~240 Hz ring) under it."""
    x = f(gate(onset(src("hmg_clack_*.mp3", i, rate)), hold, tau), "highpass", 160)
    if heft > 0.0:
        t = np.arange(len(x)) / SR
        knock = (np.sin(2 * np.pi * 112 * t) * np.exp(-t / 0.03) + 0.5 * np.sin(2 * np.pi * 243 * t) * np.exp(-t / 0.05))
        x = x / peak(x) + knock * heft
    return x


def ir(rng, length, tau, lp_early=2400, lp_late=700, taps=((0.21, 0.5), (0.47, 0.32), (0.83, 0.18))):
    """A terrain reverb: diffuse noise decaying (darker as it goes) plus discrete slapbacks."""
    t = t_axis(length)
    n = rng.standard_normal(len(t))
    bright = f(n, "lowpass", lp_early) * np.exp(-t / (tau * 0.45))
    dark = f(n, "lowpass", lp_late) * np.exp(-t / tau) * 1.6
    h = (bright + dark) * np.minimum(1.0, t / 0.03)
    # a slow roll in the decay, so it rumbles away rather than hisses
    h *= 1.0 + 0.35 * np.sin(2 * np.pi * (2.3 + rng.random()) * t + rng.random() * 6)
    h /= np.sqrt(np.sum(h ** 2))
    for at, g in taps:
        at *= rng.uniform(0.9, 1.1)
        k = int(at * SR)
        if k < len(h):
            h[k:k + 96] += np.hanning(96) * g * 0.08
    h[0] = 0.0
    return h


def wet(x, h, lp=3000, db=-14.0):
    """The reverb of `x`, its peak `db` under x's own peak."""
    w = fftconvolve(f(x, "lowpass", lp), h)[:len(x) + len(h)]
    return w * (peak(x) * 10 ** (db / 20) / peak(w))


# --- the takes ------------------------------------------------------------------------------

def dry_round(rng, i, clack_db, clack_at, crack_gain=0.55, eleven_gain=0.55, tau=0.11, clack_rate=(0.78, 0.9), heft=0.0):
    x = zeros(0.6)
    mix(x, blast(rng, tau, rng.uniform(36, 44)))
    mix(x, crack(rng, crack_gain))
    mix(x, eleven_hit(i, rng.uniform(0.86, 0.96)), 0.0, eleven_gain)
    c = clack(i, rng.uniform(*clack_rate), heft=heft)
    mix(x, c / peak(c) * 0.55, clack_at, 10 ** (clack_db / 20))
    return x


def single(i):
    rng = np.random.default_rng(100 + i)
    d = dry_round(rng, i, -4.0, rng.uniform(0.09, 0.11), crack_gain=0.7, eleven_gain=0.6, tau=0.13, clack_rate=(0.6, 0.68), heft=0.7)
    h = ir(rng, 1.7, 0.42)
    out = zeros(2.0)
    mix(out, d)
    mix(out, wet(d, h, 3000, -13.0))
    out = fade_out(out, 1.4, 1.95)
    return norm(out, -1.0)


def auto_round(i):
    rng = np.random.default_rng(200 + i)
    d = dry_round(rng, i, -15.0, rng.uniform(0.028, 0.036), crack_gain=0.6, eleven_gain=0.5, tau=0.095)
    h = ir(rng, 0.25, 0.06, 3000, 900, taps=())
    out = zeros(0.32)
    mix(out, d)
    mix(out, wet(d, h, 3000, -16.0))
    out = fade_out(out, 0.14, 0.32)
    return norm(out, -1.5)


def stop_tail(i, rounds_db_ref):
    """The echo of a burst rolling away from the moment the last round's dry sound has gone."""
    rng = np.random.default_rng(300 + i)
    train = zeros(0.8)
    for k in range(10):
        mix(train, dry_round(rng, k, -15.0, 0.03, 0.6, 0.5, 0.095), k / RATE)
    h = ir(rng, 2.6, 0.55, 2000, 600)
    w = wet(train, h, 2500, -11.0)
    start = int((9 / RATE + 0.12) * SR)
    tail = w[start:start + int(2.4 * SR)].copy()
    tail *= np.minimum(1.0, np.arange(len(tail)) / (0.012 * SR))
    # the last action cycling back to rest after the last round
    mix(tail, clack((i + 1) % 3, 0.8, 0.04, 0.05), 0.02, 0.10)
    tail = fade_out(tail, 1.6, 2.4)
    return tail * rounds_db_ref


def near(i, single_dry_fn):
    rng = np.random.default_rng(400 + i)
    d = dry_round(rng, i, -16.0, 0.07, crack_gain=0.9, eleven_gain=0.6, tau=0.1)
    h = ir(rng, 0.9, 0.18, 3000, 900, taps=((0.12, 0.7), (0.3, 0.3)))
    out = zeros(0.95)
    mix(out, f(d, "lowpass", 12000))
    mix(out, wet(d, h, 3000, -10.0))
    return norm(fade_out(out, 0.6, 0.95), -0.5)


def far(i):
    rng = np.random.default_rng(500 + i)
    d = dry_round(rng, i, -40.0, 0.07, crack_gain=0.25, eleven_gain=0.5, tau=0.09)
    d = f(f(d, "lowpass", 1700, 4), "highpass", 55)
    h = ir(rng, 2.2, 0.6, 1400, 500, taps=((0.38, 0.6), (0.71, 0.4), (1.1, 0.2)))
    out = zeros(2.2)
    mix(out, d, 0.0, 0.8)
    mix(out, wet(d, h, 1500, -5.0))
    return norm(fade_out(out, 1.5, 2.2), -0.5)


def write_wav(path, x):
    x = np.clip(x, -1.0, 1.0)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


# --- demos: the game's playback, offline ----------------------------------------------------

def cockpit_bus(x, rng):
    """The OwnGun bus inside the cockpit (RifleFx.set_space): a gentle 12 dB low-pass at 5 kHz,
    a little low-end body lift, -2.5 dB; plus CockpitAudio.gun's synthesized hull thump."""
    y = f(x, "lowpass", 5000, 2)
    y += f(y, "lowpass", 120, 2) * 0.35
    return y * 10 ** (-2.5 / 20)


def thump_train(times, length):
    out = zeros(length)
    t = t_axis(0.3)
    for at in times:
        mix(out, np.sin(2 * np.pi * (38 + np.random.rand() * 8) * t) * np.exp(-t * 20) * 0.3, at)
    return out


def demos(dd, singles, rounds, stops):
    os.makedirs(dd, exist_ok=True)
    rng = np.random.default_rng(7)

    def play(take, pitch, db):
        y = take
        if abs(pitch - 1.0) > 1e-3:
            idx = np.arange(0, len(take) - 1, pitch)
            y = np.interp(idx, np.arange(len(take)), take)
        return y * 10 ** (db / 20)

    def render(kind):
        # SEMI: one shot; SEMI x5 in rhythm (~0.42 s apart, a pilot's steady pulls); AUTO 2 s burst + tail
        outs = {}
        last = -1
        times = [0.25]
        x = zeros(2.6)
        k = 1
        mix(x, play(singles[k], rng.uniform(0.96, 1.03), 0.0), 0.25)
        outs["single"] = (x, times)
        x = zeros(4.2)
        times = []
        for n in range(5):
            k = (last + 1 + rng.integers(0, len(singles) - 1)) % len(singles)
            last = k
            at = 0.25 + n * 0.42 + rng.uniform(-0.03, 0.03)
            times.append(at)
            mix(x, play(singles[k], rng.uniform(0.96, 1.03), rng.uniform(-1.0, 0.5)), at)
        outs["semi5"] = (x, times)
        x = zeros(4.8)
        times = []
        t = 0.25
        last = -1
        while t < 2.25:
            k = (last + 1 + rng.integers(0, len(rounds) - 1)) % len(rounds)
            last = k
            times.append(t)
            mix(x, play(rounds[k], rng.uniform(0.95, 1.03), rng.uniform(-1.5, 0.5)), t)
            t += 1.0 / RATE * rng.uniform(0.95, 1.05)
        mix(x, play(stops[0], 1.0, -2.0), times[-1] + 1.0 / RATE)
        outs["auto2s"] = (x, times)
        res = {}
        for name, (x, times) in outs.items():
            if kind == "cockpit":
                y = cockpit_bus(x, rng) + thump_train(times, len(x) / SR)
            else:
                y = x * 10 ** (2.0 / 20)
            res[name] = y
        return res

    allr = {"outside": render("outside"), "cockpit": render("cockpit")}
    pk = max(peak(y) for r in allr.values() for y in r.values())
    for kind, r in allr.items():
        for name, y in r.items():
            # one common gain: the cockpit versions keep their real level difference
            yy = np.tanh(y / pk * 1.1) / np.tanh(1.1) * 0.95
            p = os.path.join(dd, "%s_%s.wav" % (name, kind))
            write_wav(p, yy)
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", p, "-b:a", "192k", p[:-4] + ".mp3"])
    print("demos ->", dd)


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    singles = [single(i) for i in range(4)]
    rounds = [auto_round(i) for i in range(6)]
    ref = 10 ** (-1.5 / 20) / max(peak(dry_round(np.random.default_rng(200 + i), i, -15.0, 0.03, 0.6, 0.5, 0.095)) for i in range(3))
    stops = [stop_tail(i, ref) for i in range(3)]
    for i, x in enumerate(singles):
        write_wav(os.path.join(out, "ar_single_%d.wav" % (i + 1)), x)
    for i, x in enumerate(rounds):
        write_wav(os.path.join(out, "ar_shot_%d.wav" % (i + 1)), x)
    for i, x in enumerate(stops):
        write_wav(os.path.join(out, "ar_stop_%d.wav" % (i + 1)), x)
    for i in range(3):
        write_wav(os.path.join(out, "ar_near_%d.wav" % (i + 1)), near(i, None))
        write_wav(os.path.join(out, "ar_far_%d.wav" % (i + 1)), far(i))
    print("takes ->", out, "stop tail peak %.2f" % max(peak(s) for s in stops))
    if "--demo" in sys.argv:
        demos(sys.argv[sys.argv.index("--demo") + 1], singles, rounds, stops)


if __name__ == "__main__":
    main()
