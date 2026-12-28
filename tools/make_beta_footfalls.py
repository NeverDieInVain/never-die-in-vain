"""The heavy BETA's footfalls (scripts/beta_footfalls.gd), as WAV takes.

  d_step_1..4      one Destroyer foot coming down close: a sub-bass boom (swept sine, 70 -> 30 Hz),
                   a chest thud that still reads on small speakers, the ground cracking (crunch,
                   gravel pattering down) and a short rumble of the earth
  d_far_1..3       the same heard from a few hundred metres: the sub boom and a dull thud, the
                   highs gone, a rolling echo
  d_herd_loop      a charging herd close by (seamless 10 s): the stampede bed plus dozens of
                   footfall grains (the gallop is heard, not a wash)
  d_herd_far_loop  a herd far off (seamless 12 s): a low growing rumble, a thump here and there
  g_step_1..4      one Grappler foot: a meaty thud, claws biting into earth and scraping stone
  g_pack_loop      Grapplers charging (seamless 8 s): fast thudding, scrabbling claws
  g_pack_far_loop  the same dulled for distance
  skitter_loop     Tank-class / Soldier-class swarm: a faint dry skittering bed

Layers: the SFX room's ElevenLabs generations (destroyer-footfall*, destroyer-herd-rumble,
ground-tremor-loop, grappler-*: requested 2026-10-08) for the real-world texture, under
synthesized layers that give the weight (swept-sine sub booms, thuds) and the crunch in the
200 Hz - 2 kHz band where the engines and wind leave room. Loops are made seamless by mixing
their grains circularly and crossfading the beds' ends into their starts.

Needs numpy + scipy, ffmpeg on PATH.
Usage: python tools/make_beta_footfalls.py <out_dir> docs/rooms/sfx/audio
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
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(int(SR / rate)), "-f", "s16le", "-"],
                         capture_output=True, stdin=subprocess.DEVNULL).stdout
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


def mix(dst, x, at=0.0, gain=1.0, wrap=False):
    o = int(at * SR)
    if wrap:  # circular: what runs off the end comes in at the start (seamless loops)
        n = len(dst)
        idx = (o + np.arange(len(x))) % n
        np.add.at(dst, idx, x * gain)
        return dst
    n = min(len(x), len(dst) - o)
    if n > 0:
        dst[o:o + n] += x[:n] * gain
    return dst


def norm(x, db=0.0):
    return x * (10 ** (db / 20) / (np.max(np.abs(x)) + 1e-12))


def env_gate(x, hold, tau, attack=0.0005):
    t = np.arange(len(x)) / SR
    e = np.where(t < hold, 1.0, np.exp(-(t - hold) / tau))
    e *= np.minimum(1.0, t / max(attack, 1e-6))
    return x * e


def onset(x, thresh_db=-30.0):
    pk = np.max(np.abs(x)) + 1e-12
    i = np.argmax(np.abs(x) > pk * 10 ** (thresh_db / 20))
    return x[max(i - int(0.002 * SR), 0):]


def hits(x, thresh_db=-10.0, gap=0.12):
    """Where the separate impacts in a recording start (a smoothed envelope's rising edges)."""
    env = np.convolve(np.abs(x), np.ones(int(0.01 * SR)) / int(0.01 * SR), mode="same")
    th = np.max(env) * 10 ** (thresh_db / 20)
    out = []
    last = -1e9
    for i in range(1, len(env)):
        if env[i] >= th > env[i - 1] and i - last > gap * SR:
            out.append(max(i - int(0.008 * SR), 0))
            last = i
    return out


def punch(rng, f0, f1, tau, length=0.4, drive=2.5, sweep=0.03):
    """A swept sine thump (f0 falling to f1), soft-clipped."""
    t = t_axis(length)
    fr = f1 + (f0 - f1) * np.exp(-t / sweep)
    ph = 2 * np.pi * np.cumsum(fr) / SR
    x = np.sin(ph) * np.exp(-t / tau) * np.minimum(1.0, t / 0.002)
    return np.tanh(x * drive) / np.tanh(drive)


def noise_burst(rng, lo, hi, tau, length=0.3, attack=0.0008):
    t = t_axis(length)
    x = rng.uniform(-1, 1, len(t)) * np.exp(-t / tau) * np.minimum(1.0, t / attack)
    return f(f(x, "highpass", lo, 2), "lowpass", hi, 2)


def gravel(rng, out, t0, t1, n, lo=700, hi=5000, gain=0.1):
    for k in range(n):
        mix(out, norm(noise_burst(rng, lo, hi, rng.uniform(0.002, 0.006), 0.03)), rng.uniform(t0, t1), gain * rng.uniform(0.4, 1.0))


def echo(out, body, rng, t0, spread, gain, lp, hp, taps=6):
    e = f(f(body, "lowpass", lp), "highpass", hp)
    for k in range(taps):
        mix(out, e, t0 + spread * k / taps + rng.uniform(0, spread / taps), gain * rng.uniform(0.5, 1.0) * (1.0 - 0.5 * k / taps) / np.sqrt(taps) * 1.6)


def loop_bed(x, sec, xfade=1.0):
    """A recording cut to `sec` s whose tail is crossfaded into its head: a seamless loop."""
    n = int(sec * SR)
    k = int(xfade * SR)
    x = np.resize(x, n + k) if len(x) < n + k else x[:n + k]
    y = x[:n].copy()
    w = np.linspace(0.0, 1.0, k)
    y[:k] = y[:k] * np.sqrt(w) + x[n:n + k] * np.sqrt(1.0 - w)
    return y


def finish(x, name, peak_db=-1.0, fade=0.03, hp=22, loop=False):
    x = f(x, "highpass", hp, 2)
    if loop:  # (filtering a loop circularly: run it twice and keep the second pass)
        x = f(np.concatenate([x, x]), "highpass", hp, 2)[len(x):]
    x = norm(x, peak_db)
    if not loop:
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
    return x


# --- Destroyer ---

D_TAKES = ["destroyer-footfall-2*.mp3", "destroyer-footfall-b-*.mp3"]


def d_take(i, rate=1.0):
    pat = D_TAKES[i % 2]
    return onset(src(pat, i // 2, rate))


def g_steps_pool():
    """Single Grappler impacts: the claw-step takes and each impact cut out of the running take."""
    pool = [onset(src("grappler-claw-step-*.mp3", k)) for k in range(2)]
    run = src("grappler-steps-*.mp3")
    for h in hits(run, -9.0):
        pool.append(run[h:h + int(0.35 * SR)])
    return pool


def make_d_step(i, crunch_src):
    rng = np.random.default_rng(1100 + i)
    L = 1.7
    out = zeros(L)
    rec = env_gate(f(d_take(i, rng.uniform(0.85, 1.0)), "highpass", 25), rng.uniform(0.18, 0.26), rng.uniform(0.25, 0.35))
    mix(out, norm(rec), 0.0, 0.75)
    # The weight: a sub boom falling from ~70 to ~30 Hz with a long body.
    mix(out, norm(punch(rng, rng.uniform(64, 76), rng.uniform(28, 33), rng.uniform(0.2, 0.26), 1.2, 2.2, 0.06)), 0.004, 1.0)
    # The thud that still reads on small speakers (a laptop has no 30 Hz).
    mix(out, norm(punch(rng, rng.uniform(170, 200), rng.uniform(72, 85), rng.uniform(0.05, 0.07), 0.4, 2.0, 0.015)), 0.0, 0.55)
    # The ground cracking: a low-mid crunch (the claw takes slowed right down), gravel after.
    c = crunch_src[i % len(crunch_src)]
    c = onset(c)
    c = np.interp(np.arange(0, len(c), 0.5), np.arange(len(c)), c)  # an octave down
    c = env_gate(f(f(c, "highpass", 180), "lowpass", 3000), 0.08, 0.12)
    mix(out, norm(c), rng.uniform(0.0, 0.01), 0.9)
    mix(out, norm(noise_burst(rng, 220, 1800, rng.uniform(0.04, 0.06), 0.5)), 0.002, 0.7)
    gravel(rng, out, 0.06, 0.9, rng.integers(14, 22), gain=0.14)
    # The earth rumbling on a moment.
    mix(out, norm(noise_burst(rng, 25, 110, rng.uniform(0.35, 0.5), 1.5, 0.02)), 0.01, 0.35)
    return finish(np.tanh(out * 1.5) / np.tanh(1.5), "d_step_%d" % (i + 1))


def make_d_far(i):
    rng = np.random.default_rng(1300 + i)
    L = 2.4
    out = zeros(L)
    mix(out, norm(punch(rng, rng.uniform(52, 60), rng.uniform(26, 30), rng.uniform(0.28, 0.36), 1.6, 1.6, 0.08)), 0.0, 1.0)
    mix(out, norm(punch(rng, rng.uniform(110, 130), rng.uniform(55, 62), rng.uniform(0.08, 0.1), 0.5, 1.5, 0.02)), 0.01, 0.45)
    rec = env_gate(f(f(d_take(i + 1, 0.9), "lowpass", 450), "highpass", 25), 0.3, 0.4)
    mix(out, norm(rec), 0.0, 0.6)
    mix(out, norm(noise_burst(rng, 120, 600, 0.07, 0.6, 0.006)), 0.01, 0.25)  # the dull crunch at range
    body = out[: int(0.5 * SR)].copy()
    echo(out, body, rng, rng.uniform(0.25, 0.32), 0.5, 0.35, 260, 25, 7)
    return finish(out, "d_far_%d" % (i + 1))


def make_d_herd(steps, fars):
    rng = np.random.default_rng(1500)
    L = 10.0
    out = zeros(L)
    bed = f(src("destroyer-herd-rumble-*.mp3"), "lowpass", 2500)
    mix(out, norm(loop_bed(bed, L)), 0.0, 0.55)
    tr = src("ground-tremor-loop-*.mp3")
    mix(out, norm(loop_bed(tr, L)), 0.0, 0.4)
    # The gallop: many feet, each a footfall grain (some close, most further off), placed round the loop.
    for k in range(70):
        s = steps[rng.integers(len(steps))] if rng.uniform() < 0.45 else fars[rng.integers(len(fars))]
        g = rng.uniform(0.12, 0.5)
        mix(out, f(s, "lowpass", rng.uniform(900, 2400)), rng.uniform(0, L), g, wrap=True)
    return finish(np.tanh(out * 1.2) / np.tanh(1.2), "d_herd_loop", -1.5, loop=True)


def make_d_herd_far(fars):
    rng = np.random.default_rng(1600)
    L = 12.0
    out = zeros(L)
    tr = src("ground-tremor-loop-*.mp3")
    mix(out, norm(loop_bed(f(tr, "lowpass", 300), L)), 0.0, 0.6)
    bed = f(src("destroyer-herd-rumble-*.mp3"), "lowpass", 260)
    mix(out, norm(loop_bed(bed, L, 1.5)), 0.0, 0.55)
    for k in range(40):
        mix(out, f(fars[rng.integers(len(fars))], "lowpass", 300), rng.uniform(0, L), rng.uniform(0.15, 0.45), wrap=True)
    return finish(out, "d_herd_far_loop", -1.5, loop=True)


# --- Grappler ---

def make_g_step(i, pool):
    rng = np.random.default_rng(2100 + i)
    L = 0.8
    out = zeros(L)
    rec = pool[(i * 3 + 1) % len(pool)]
    mix(out, norm(env_gate(f(rec, "highpass", 90), 0.08, 0.09)), 0.0, 0.7)
    mix(out, norm(punch(rng, rng.uniform(105, 125), rng.uniform(46, 54), rng.uniform(0.07, 0.09), 0.5, 2.0, 0.02)), 0.0, 0.9)
    mix(out, norm(punch(rng, rng.uniform(260, 300), rng.uniform(120, 140), rng.uniform(0.025, 0.035), 0.2, 1.6, 0.01)), 0.0, 0.45)
    mix(out, norm(noise_burst(rng, 300, 2200, rng.uniform(0.025, 0.035), 0.3)), 0.002, 0.4)  # the earth giving
    # Claws biting in and scraping: a few sharp grains, a short scrape.
    for k in range(rng.integers(3, 6)):
        mix(out, norm(noise_burst(rng, 1500, 6500, 0.0015, 0.02)), rng.uniform(0.0, 0.05), rng.uniform(0.15, 0.3))
    t = t_axis(0.12)
    scr = rng.uniform(-1, 1, len(t)) * np.minimum(1, t / 0.01) * np.exp(-t / 0.04)
    mix(out, norm(f(f(scr, "highpass", 1800), "lowpass", 5000)), rng.uniform(0.02, 0.05), 0.18)
    gravel(rng, out, 0.03, 0.4, rng.integers(5, 9), 900, 5000, 0.07)
    return finish(np.tanh(out * 1.4) / np.tanh(1.4), "g_step_%d" % (i + 1))


def make_g_pack(steps, far=False):
    rng = np.random.default_rng(2500 + int(far))
    L = 8.0
    out = zeros(L)
    bed = src("grappler-pack-loop-*.mp3")
    bed = f(bed, "lowpass", 1200 if far else 6000)
    mix(out, norm(loop_bed(bed, L)), 0.0, 0.4 if far else 0.5)
    for k in range(90):
        s = steps[rng.integers(len(steps))]
        if far:
            s = f(s, "lowpass", 700)
        mix(out, s, rng.uniform(0, L), rng.uniform(0.15, 0.55), wrap=True)
    if far:  # (circularly, so the loop point stays clean)
        out = f(np.concatenate([out, out]), "lowpass", 800, 4)[len(out):]
    return finish(np.tanh(out * 1.2) / np.tanh(1.2), "g_pack_far_loop" if far else "g_pack_loop", -1.5, hp=35, loop=True)


def make_skitter():
    rng = np.random.default_rng(2900)
    L = 6.0
    out = zeros(L)
    bed = src("grappler-pack-loop-*.mp3", 0, 1.6)  # sped up: small feet
    mix(out, norm(loop_bed(f(bed, "highpass", 700), L)), 0.0, 0.5)
    for k in range(400):  # hundreds of tiny feet
        mix(out, norm(noise_burst(rng, 1200, 6000, rng.uniform(0.001, 0.003), 0.015)), rng.uniform(0, L), rng.uniform(0.05, 0.2), wrap=True)
    return finish(out, "skitter_loop", -3.0, hp=300, loop=True)


pool = g_steps_pool()
d_steps = [make_d_step(i, pool) for i in range(4)]
d_fars = [make_d_far(i) for i in range(3)]
make_d_herd(d_steps, d_fars)
make_d_herd_far(d_fars)
g_steps = [make_g_step(i, pool) for i in range(4)]
make_g_pack(g_steps)
make_g_pack(g_steps, True)
make_skitter()
