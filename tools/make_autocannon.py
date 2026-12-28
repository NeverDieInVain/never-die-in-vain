"""The pilot's guns and the BETA's flesh as the guns hit it (the Developer 2026-10-16: "the 36 mm right now are
laser pointers"; "some kind of splatter noise for when BETA flesh is hit"). Autocannons, not rifles: every
report is built from four parts, each calibre its own weight:

  THUMP  the propellant going off in a chamber the size of a fire hydrant: a swept sine (110 -> 45 Hz on the
         36 mm, 85 -> 33 on the 57, 62 -> 26 on the 120) saturated so it reads on small speakers, a 90-260 Hz
         "chest punch" band, and the first ~120 ms of a generated heavy autocannon shot (ElevenLabs: a 35 mm
         Oerlikon, a Bofors 57 mm, a 120 mm tank gun) for real air and texture.
  CRACK  the shell leaving supersonic: an N-wave (1.6 ms on the 36, 2.6 on the 57, 4 on the 120: the bigger
         the shell, the longer and lower the crack) and a bright snap.
  BOOM   the blast rolling off the terrain: a low noise swell and a slapback ~90 ms later, a rolling echo on
         the single shots and the heavy guns (a generated cannon echo under a synthesized terrain reverb).
  CLANK  the mechanism, heard from the seat only (RifleFx plays it on its own voices, never outside): the
         breech cycling, a generated autocannon breech under a damped steel knock.

Takes (audio/sfx/):
  ac36_shot_1..6    a 36 mm round of a burst (AUTO): thump + crack + a short boom, ~0.36 s, so at 18 a second
                    a gun's rounds chug instead of smearing into a buzz (the boom tails overlap into the roar).
  ac36_single_1..4  a SEMI round on its own: the full report with its rolling echo (2 s).
  ac36_stop_1..3    let go: the burst's echo rolling away over the terrain.
  ac36_clank_1..4   the mechanism (seat only); the 57 mm plays it pitched down (its heavier breech).
  ac57_1..4         the 57 mm pylon autocannon: heavier, slower, a deep boom and a rolling echo (1.4 s).
  ac120_1..3        the 120 mm: a huge blast, sub-bass thump, a long rolling thunder (3 s).
  ar_near_1..3,     other machines' 36 mm (GunAudio's "ar_shot" family): the same takes at distance (near:
  ar_far_1..3       presence and a slapback; far: dull, the crack gone, a long rolling echo).
  flesh_hit_1..8    a round landing in BETA flesh: a meaty thwack (a generated wet impact, a synthesized
                    150-600 Hz body knock) with a short wet slap on top. ~0.35 s.
  flesh_squelch_1..4  a chunk torn off: a thick wet squelch and splatter (~0.8 s).
  flesh_kill_1..4   a kill: a wet burst of flesh and chitin, chunks slapping down (~1.3 s).
  flesh_chew_loop   sustained fire into flesh: a dense chewing bed (2.4 s, seamless), faded in by hit rate.

Sources: sound-inbox/sfx_gen/ (node tools/sfx_gen.mjs, ElevenLabs sound generation, 2026-10-16: ac36_src,
ac36_mech, ac57_src, ac120_src, gun_boom_tail, flesh_thwack, flesh_squelch, flesh_burst, flesh_chew), and
the synthesis here. No small arms anywhere (the reverted 2026-10-16 pass used .50 cal / rifle cracks: rifles).

Demos (--demo <dir>): offline mixes as the game plays them (a 2 s burst from both hand guns, the 57 mm at 3 a
second, a 120 mm, a burst into flesh) in the seat and outside.
Needs numpy + scipy, ffmpeg on PATH.
Usage: python tools/make_autocannon.py <out_dir> [--demo <demo_dir>]   then copy <out>/*.wav to audio/sfx/.
"""
import glob, os, subprocess, sys, wave
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve

SR = 48000
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "sound-inbox", "sfx_gen")
RATE = 18.0  # rounds/s: the hand Type 87s
## BOOM-FIRST (the Developer 2026-11-16, after TSF FOREFRONT's guns: ours "a bit more 'submachine' gun weak calibre"; theirs peaks
## in the low end ~5 dB over the 1.6 kHz crack, ours had the crack on top). The 36 mm's kick and thump up and longer, the crack
## down, the 1-3 kHz snap cut, the low end shelved up and the round driven into a soft clip so a burst is a dense wall.
BOOM_FIRST = True
## MINI EXPLOSIONS (the Developer 2026-11-16: still "a tg-tg-tg-tg sound to it that cues light caliber, the forefront one sounds like
## miniexplosions chained together"). Measured: theirs crackles (the mids / highs swing ~27 dB round to round, ours 9) over an irregular
## low end; ours was a smooth wash on a dead-regular synthesized sine kick (the "tg"). So a round is built from real blast material: a
## short slice of a shell blast's fireball (a different slice each take: irregular crackle), a low noise thump (no tonal sine), the
## generated round's body under it, and only a trace of the N-wave crack; held ~25 ms and gone by ~70 ms, so chained at 18-36 a
## second the rounds butt up against each other into a crackling roll (RifleFx.CUT_TAIL cuts each one at the next).
MINI_EXPL = True
EXPL_SRC = os.path.join(ROOT, "audio", "sfx")


def expl_slice(rng, length=0.075):
    """A slice of a real shell blast's fireball: from its onset or a little in (the crackle), pitched about, darkened."""
    name = ["expl_shell_1.mp3", "expl_shell_2.mp3", "shell_blast_1.mp3", "shell_blast_2.mp3", "shell_blast_3.mp3"][int(rng.integers(0, 5))]
    x = decode(os.path.join(EXPL_SRC, name), rng.uniform(1.05, 1.35))
    x = onset(x, -30.0)
    a = int(rng.uniform(0.0, 0.05) * SR)
    r = x[a:a + int(length * SR)].copy()
    r = f(f(r, "lowpass", rng.uniform(3200, 4800)), "highpass", 35)
    t = np.arange(len(r)) / SR
    env = np.minimum(1.0, t / 0.0008) * np.where(t < 0.022, 1.0, np.exp(-(t - 0.022) / 0.016))
    r *= env
    return r / peak(r)


def decode(path, rate=1.0):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(int(SR / rate)), "-f", "s16le", "-"],
                         capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0


def src(pattern, idx, rate=1.0):
    files = sorted(glob.glob(os.path.join(SRC, pattern)))
    return decode(files[idx % len(files)], rate)


def f(x, kind, fc, order=2):
    return sosfilt(butter(order, fc, btype=kind, fs=SR, output="sos"), x)


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], btype="bandpass", fs=SR, output="sos"), x)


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


def rms(x):
    return np.sqrt(np.mean(x ** 2)) + 1e-12


def onset(x, thresh_db=-24.0):
    i = int(np.argmax(np.abs(x) > peak(x) * 10 ** (thresh_db / 20)))
    return x[max(i - int(0.001 * SR), 0):]


def gate(x, hold, tau, attack=0.0004):
    t = np.arange(len(x)) / SR
    e = np.where(t < hold, 1.0, np.exp(-(t - hold) / tau)) * np.minimum(1.0, t / attack)
    n = min(int((hold + tau * 7) * SR), len(x))
    return (x * e)[:n]


def fade_out(x, start, end=None):
    end = len(x) / SR if end is None else end
    t = np.arange(len(x)) / SR
    g = np.clip((end - t) / max(end - start, 1e-6), 0.0, 1.0)
    return x * g * g


def resample(x, pitch):
    if abs(pitch - 1.0) < 1e-3:
        return x
    idx = np.arange(0, len(x) - 1, pitch)
    return np.interp(idx, np.arange(len(x)), x)


def comp(x, thresh_db=-14.0, ratio=4.0, att=0.002, rel=0.08, makeup_db=0.0):
    """A plain feed-forward compressor on the peak envelope (to glue the layers, raise the body)."""
    a1 = np.exp(-1.0 / (att * SR))
    r1 = np.exp(-1.0 / (rel * SR))
    env = np.zeros_like(x)
    e = 0.0
    ax = np.abs(x)
    for i in range(len(x)):
        v = ax[i]
        e = a1 * e + (1 - a1) * v if v > e else r1 * e + (1 - r1) * v
        env[i] = e
    lv = 20 * np.log10(env + 1e-9)
    over = np.maximum(lv - thresh_db, 0.0)
    g = 10 ** ((-over * (1 - 1 / ratio) + makeup_db) / 20)
    return x * g


# --- the four parts -------------------------------------------------------------------------

def crack(rng, ms, snap_tau, bright=1.0):
    """The shell leaving supersonic: an N-wave `ms` long and a snap (bigger shell: longer, lower)."""
    x = zeros(0.06)
    n = int(ms / 1000.0 * SR)
    x[:n] = np.linspace(1.0, -1.0, n)
    x[:n] *= 1.0 - 0.15 * rng.random()
    snap = f(rng.standard_normal(len(x)), "highpass", 1200 * bright) * np.exp(-t_axis(0.06) / snap_tau)
    x = x + snap * 0.8
    # the real air of a heavy gun's crack: the generated 57 mm's first 30 ms, the highs only
    real = f(gate(onset(src("ac57_src_*.mp3", int(rng.integers(0, 8)), rng.uniform(0.9, 1.05))), 0.012, 0.012), "highpass", 1500)
    mix(x, real / peak(real), 0.0, 0.5)
    return f(x, "lowpass", min(13000 * bright, 20000))


def thump(rng, f_hi, f_lo, tau, punch_tau, body_lo=90.0, body_hi=260.0, texture="ac36_src_*.mp3", tex_gain=0.6, tex_hold=0.08):
    """The propellant: a swept sine saturated (harmonics for small speakers), a chest-punch band, real texture."""
    length = max(tau * 7, 0.3)
    t = t_axis(length)
    fr = f_lo + (f_hi - f_lo) * np.exp(-t / (tau * 0.45))
    ph = 2 * np.pi * np.cumsum(fr) / SR
    sweep = np.sin(ph) * np.exp(-t / tau) * np.minimum(1.0, t / 0.0015)
    sweep = np.tanh(sweep * 2.2) / np.tanh(2.2)
    punch = bp(rng.standard_normal(len(t)), body_lo, body_hi, 2) * np.exp(-t / punch_tau)
    punch = punch / peak(punch)
    blast = f(rng.standard_normal(len(t)), "lowpass", 2400) * np.exp(-t / (punch_tau * 0.35))
    blast = blast / peak(blast)
    x = sweep * 1.0 + punch * 0.85 + blast * 0.45
    tex = onset(src(texture, int(rng.integers(0, 8)), rng.uniform(0.92, 1.04)))
    tex = f(gate(tex, tex_hold, tex_hold * 0.8), "highpass", 30)
    mix(x, tex / peak(tex), 0.0, tex_gain)
    return x


def ir(rng, length, tau, lp_early=2400, lp_late=700, taps=((0.21, 0.5), (0.47, 0.32), (0.83, 0.18))):
    """A terrain reverb: diffuse noise decaying (darker as it goes) plus discrete slapbacks off the hills."""
    t = t_axis(length)
    n = rng.standard_normal(len(t))
    bright = f(n, "lowpass", lp_early) * np.exp(-t / (tau * 0.45))
    dark = f(n, "lowpass", lp_late) * np.exp(-t / tau) * 1.6
    h = (bright + dark) * np.minimum(1.0, t / 0.03)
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
    w = fftconvolve(f(x, "lowpass", lp), h)[:len(x) + len(h)]
    return w * (peak(x) * 10 ** (db / 20) / peak(w))


def boom(rng, length, tau, lp=320.0, slap_at=0.09, slap_db=-9.0, x_for_slap=None):
    """The blast off the ground: a low swell, a slapback of the report (dull) from the terrain."""
    t = t_axis(length)
    b = f(rng.standard_normal(len(t)), "lowpass", lp, 4) * np.minimum(1.0, t / 0.012) * np.exp(-t / tau)
    b = b / peak(b)
    if x_for_slap is not None:
        s = f(x_for_slap, "lowpass", 1500)
        mix(b, s / peak(s), slap_at * rng.uniform(0.85, 1.15), 10 ** (slap_db / 20) * 2.0)
    return b


def echo_layer(rng, length):
    """A generated cannon echo rolling away across valleys (no shot in it), darkened."""
    e = src("gun_boom_tail_*.mp3", int(rng.integers(0, 8)), rng.uniform(0.9, 1.05))
    e = f(e[int(0.05 * SR):], "lowpass", 900)
    e = e[:int(length * SR)]
    e *= np.minimum(1.0, np.arange(len(e)) / (0.08 * SR))
    return fade_out(e / peak(e), length * 0.55, length)


def clank_take(i, heavy=False):
    """The mechanism (seat only): the generated breech cycling, gated, over a damped steel knock."""
    rng = np.random.default_rng(900 + i)
    m = onset(src("ac36_mech_*.mp3", i, rng.uniform(0.85, 0.98)))
    m = bp(gate(m, 0.04, 0.035), 180, 5000)
    t = t_axis(0.25)
    knock = (np.sin(2 * np.pi * 128 * t) * np.exp(-t / 0.022) + 0.55 * np.sin(2 * np.pi * 311 * t) * np.exp(-t / 0.03)
             + 0.25 * np.sin(2 * np.pi * 1180 * t) * np.exp(-t / 0.012))
    # the frame ringing with it: a few low-mid steel modes (180-300 Hz), loose, ~0.12 s
    hull = sum(np.sin(2 * np.pi * fq * t + rng.random() * 6) * np.exp(-t / tk) * g
               for fq, tk, g in ((rng.uniform(176, 192), 0.12, 0.6), (rng.uniform(231, 247), 0.09, 0.45), (rng.uniform(288, 304), 0.07, 0.3)))
    click = bp(rng.standard_normal(len(t)), 2000, 4200) * np.exp(-t / 0.006)  # the bolt slamming into battery
    x = zeros(0.3)
    mix(x, m / peak(m), 0.0, 0.7)
    mix(x, knock, 0.004, 0.7)
    mix(x, hull, 0.004, 0.5)
    mix(x, click / peak(click), 0.0, 0.35)
    return norm(fade_out(x, 0.15, 0.3), -1.0)


# --- the guns -------------------------------------------------------------------------------

BURST_ONSETS = (0.088, 0.174, 0.26, 0.351, 0.445, 0.537, 0.626)  # the rounds in ac36_burst_1 (a generated 30 mm burst)


def round36(rng, k, length=0.088):
    """One real autocannon round out of the generated 30 mm burst, pitched down a little (a 36 mm, bigger)."""
    x = src("ac36_burst_*.mp3", 0)
    a = int((BURST_ONSETS[k % len(BURST_ONSETS)] - 0.003) * SR)
    r = x[a:a + int(length * SR)].copy()
    r = resample(f(r, "highpass", 55), rng.uniform(0.86, 0.93))
    n = len(r)
    t = np.arange(n) / SR
    r *= np.clip((n / SR - t) / (0.03), 0.0, 1.0) * np.minimum(1.0, t / 0.0015)
    return r / peak(r)


def report36_expl(rng, single=False, k=None):
    """MINI_EXPL: a round as a little explosion (see MINI_EXPL)."""
    k = int(rng.integers(0, len(BURST_ONSETS))) if k is None else k
    x = zeros(0.6 if not single else 2.2)
    ex = expl_slice(rng, 0.075 if not single else 0.16)
    mix(x, ex, 0.0, 1.0)
    if rng.uniform() < 0.7:
        mix(x, expl_slice(rng, 0.05), rng.uniform(0.004, 0.012), rng.uniform(0.35, 0.6))  # (a second pop in it: irregular)
    t = t_axis(0.12)
    nz = f(f(rng.standard_normal(len(t)), "lowpass", 140, 4), "highpass", 30)
    nz *= np.minimum(1.0, t / 0.001) * np.where(t < 0.018, 1.0, np.exp(-(t - 0.018) / 0.02))
    mix(x, nz / peak(nz), 0.0, 0.75)  # (the low thump as noise: weight, no pitch, no "tg")
    body = round36(rng, k, 0.07 if not single else 0.12)
    mix(x, body, 0.0, 0.45)
    cr = crack(rng, rng.uniform(1.0, 1.25), 0.0035, 1.2)
    mix(x, cr / peak(cr), 0.0, 0.1)
    if single:
        dry = x[:int(0.2 * SR)].copy()
        mix(x, boom(rng, 1.2, 0.26, 420.0, x_for_slap=dry), 0.006, 0.3)
    x = np.tanh(x / peak(x) * 2.0) / np.tanh(2.0)
    return x


def report36(rng, single=False, k=None):
    if MINI_EXPL:
        return report36_expl(rng, single, k)
    """THUMP + CRACK + BOOM of a 36 mm round: a real 30 mm round (ElevenLabs) for the blast's body, a tight
    synthesized sub kick under it (45-95 Hz, < 80 ms: chest, not a drone), an N-wave snap on top (3-5 kHz
    bite), and the boom off the ground."""
    k = int(rng.integers(0, len(BURST_ONSETS))) if k is None else k
    body = round36(rng, k, 0.088 if not single else 0.12)
    t = t_axis(0.3)
    fr = 50.0 + 45.0 * np.exp(-t / 0.018)
    kick = np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.exp(-t / ((0.046 if BOOM_FIRST else 0.032) if not single else 0.07)) * np.minimum(1.0, t / 0.001)
    kick = np.tanh(kick * 1.8) / np.tanh(1.8)
    # the 80-120 Hz thump (what reads as weight on ordinary speakers), reset well before the next round
    thmp = np.sin(2 * np.pi * rng.uniform(92, 108) * t) * np.exp(-t / 0.03) * np.minimum(1.0, t / 0.001)
    punch = bp(rng.standard_normal(len(t)), 100, 240) * np.exp(-t / 0.022)
    cr = crack(rng, rng.uniform(1.0, 1.25), 0.0035, 1.6)
    x = zeros(0.6 if not single else 2.2)
    mix(x, body, 0.0, 1.0)
    hv = BOOM_FIRST
    mix(x, kick, 0.0, 0.8 if hv else 0.55)
    mix(x, thmp, 0.0, 0.45 if hv else 0.35)
    mix(x, punch / peak(punch), 0.0, 0.45 if hv else 0.3)
    mix(x, cr / peak(cr), 0.0, (0.42 if hv else 0.42) if not single else (0.5 if hv else 0.5))
    dry = x[:int(0.2 * SR)].copy()
    bm = boom(rng, 0.55 if not single else 1.2, 0.06 if not single else 0.26, 420.0, x_for_slap=dry)
    mix(x, bm, 0.006, 0.14 if not single else 0.3)
    x = x - bp(x, 400, 600, 1) * 0.3  # (~-3 dB at 400-600 Hz: no cardboard box)
    if BOOM_FIRST:
        x = np.tanh(x / peak(x) * 2.2) / np.tanh(2.2)  # (driven into a soft clip: dense, slammed)
    return x


def ac36_shot(i):
    rng = np.random.default_rng(1200 + i)
    x = report36(rng, k=i + 1)
    h = ir(rng, 0.3, 0.07, 3000, 900, taps=())
    mix(x, wet(x[:int(0.25 * SR)], h, 3000, -15.0))
    x = comp(x, -12.0, 3.0, 0.003, 0.06)
    x = fade_out(x[:int(0.36 * SR)], 0.1, 0.36) if not MINI_EXPL else fade_out(x[:int(0.2 * SR)], 0.07, 0.2)  # (short: at 36 rounds a second the tails mustn't pile into a drone)
    return norm(x, -1.0)


def ac36_pop(i):
    """MINI_EXPL's chopped round (RifleFx.CHOP): the mini explosion above 160 Hz, gated hard at 18-27 ms (one length a take) with a
    1.5 ms fade: one shared voice plays them round by round, each cutting the last, the little silences between them the crackle
    (TSF FOREFRONT's "glitch")."""
    rng = np.random.default_rng(1200 + i)
    x = report36(rng, k=i + 1)
    x = f(x, "highpass", 160, 2)
    n = int((18.0 + i * 1.8) / 1000.0 * SR)
    x = x[:n].copy()
    fl = int(0.0015 * SR)
    x[-fl:] *= np.linspace(1.0, 0.0, fl)
    return norm(x, -1.0)


def ac36_low(i):
    """MINI_EXPL's low layer under the chopped pops: the round's weight under 160 Hz, never cut (its own voices), ~0.2 s."""
    rng = np.random.default_rng(1200 + i)
    x = report36(rng, k=i + 1)
    x = f(x, "lowpass", 160, 2)
    return norm(fade_out(x[:int(0.2 * SR)], 0.06, 0.2), -1.0)


def ac36_single(i):
    rng = np.random.default_rng(1300 + i)
    x = report36(rng, True)
    d = x[:int(0.3 * SR)].copy()
    mix(x, wet(d, ir(rng, 1.8, 0.45), 3000, -12.0))
    mix(x, echo_layer(rng, 1.8), 0.08, 0.16)
    x = comp(x, -12.0, 3.0, 0.003, 0.08)
    return norm(fade_out(x[:int(2.0 * SR)], 1.4, 2.0), -1.0)


def ac36_stop(i, ref):
    """The burst's echo rolling away from the moment the last round's dry sound has gone."""
    rng = np.random.default_rng(1400 + i)
    train = zeros(0.9)
    for k in range(12):
        mix(train, report36(rng)[:int(0.3 * SR)], k / RATE)
    w = wet(train, ir(rng, 2.6, 0.55, 2000, 600), 2500, -10.0)
    start = int((11 / RATE + 0.14) * SR)
    tail = w[start:start + int(2.4 * SR)].copy()
    tail *= np.minimum(1.0, np.arange(len(tail)) / (0.012 * SR))
    mix(tail, echo_layer(rng, 2.0), 0.0, peak(tail) * 0.5)
    tail = fade_out(tail, 1.5, 2.4)
    return tail * ref


def ac57(i):
    rng = np.random.default_rng(1500 + i)
    th = thump(rng, rng.uniform(80, 90), rng.uniform(31, 36), 0.11, 0.06, 70.0, 200.0, "ac57_src_*.mp3", 0.85, 0.18)
    cr = crack(rng, rng.uniform(2.4, 2.9), 0.008, 0.8)
    x = zeros(1.6)
    mix(x, th)
    mix(x, cr / peak(cr), 0.0, 0.6)
    d = x[:int(0.35 * SR)].copy()
    mix(x, boom(rng, 0.9, 0.2, 260.0, 0.1, -8.0, d), 0.008, 0.45)
    mix(x, wet(d, ir(rng, 1.3, 0.32), 2800, -11.0))
    mix(x, echo_layer(rng, 1.4), 0.1, 0.22)
    x = x - bp(x, 240, 380, 1) * 0.3  # (~-3 dB round 300 Hz: less boxy)
    x = x - bp(x, 1500, 3000, 1) * 0.3  # (the texture's clatter under the blast, not over it)
    tb = t_axis(0.4)
    mix(x, bp(rng.standard_normal(len(tb)), 150, 250) * np.exp(-tb / 0.06) * 6.0, 0.0, peak(x) * 0.12)  # (the explosive body)
    x = x + f(x, "lowpass", 95, 2) * 0.3  # (the naval gun's pressure wave)
    x = comp(x, -13.0, 3.5, 0.003, 0.1)
    return norm(fade_out(x[:int(1.5 * SR)], 0.9, 1.5), -0.5)


def ac120(i):
    rng = np.random.default_rng(1600 + i)
    th = thump(rng, rng.uniform(60, 66), rng.uniform(24, 28), 0.19, 0.1, 50.0, 170.0, "ac120_src_*.mp3", 1.0, 0.35)
    cr = crack(rng, rng.uniform(3.6, 4.4), 0.012, 0.6)
    spike = crack(rng, 0.9, 0.006, 2.0)  # (the ear-splitting supersonic spike in the first 10 ms: 2-6 kHz)
    x = zeros(3.2)
    mix(x, th)
    mix(x, cr / peak(cr), 0.0, 0.55)
    mix(x, spike / peak(spike), 0.0, 0.7)
    d = x[:int(0.5 * SR)].copy()
    mix(x, boom(rng, 1.6, 0.4, 200.0, 0.14, -7.0, d), 0.01, 0.55)
    mix(x, wet(d, ir(rng, 2.6, 0.6, 1800, 500), 2400, -9.0))
    mix(x, echo_layer(rng, 2.8), 0.12, 0.35)
    x = comp(x, -14.0, 4.0, 0.003, 0.15)
    return norm(fade_out(x, 2.2, 3.2), -0.3)


def near36(i):
    rng = np.random.default_rng(1700 + i)
    d = report36(rng)[:int(0.35 * SR)]
    out = zeros(0.95)
    mix(out, f(d, "lowpass", 11000))
    mix(out, wet(d, ir(rng, 0.9, 0.18, 3000, 900, taps=((0.12, 0.7), (0.3, 0.3))), 3000, -10.0))
    return norm(fade_out(out, 0.6, 0.95), -0.5)


def far36(i):
    rng = np.random.default_rng(1800 + i)
    d = report36(rng)[:int(0.35 * SR)]
    d = f(f(d, "lowpass", 1500, 4), "highpass", 50)
    out = zeros(2.2)
    mix(out, d, 0.0, 0.8)
    mix(out, wet(d, ir(rng, 2.2, 0.6, 1400, 500, taps=((0.38, 0.6), (0.71, 0.4), (1.1, 0.2))), 1500, -5.0))
    return norm(fade_out(out, 1.5, 2.2), -0.5)


# --- flesh ----------------------------------------------------------------------------------

def flesh_hit(i):
    rng = np.random.default_rng(2000 + i)
    th = onset(src("flesh_thwack_*.mp3", i, rng.uniform(0.85, 1.1)))
    th = f(gate(th, 0.05, 0.06), "highpass", 45)
    sq = onset(src("flesh_squelch_*.mp3", i + 1, rng.uniform(0.95, 1.15)))
    sq = f(gate(sq, 0.04, 0.05), "highpass", 700)
    t = t_axis(0.35)
    body = bp(rng.standard_normal(len(t)), 100, 400) * np.exp(-t / 0.032)  # (the dull 100-180 Hz thud of a body taking it)
    knock = np.sin(2 * np.pi * np.cumsum(120 + 90 * np.exp(-t / 0.01)) / SR) * np.exp(-t / 0.045)
    # crunch: chitin and bone giving way, a crackle of tiny impulses through 1.5-5 kHz over ~25 ms
    cr = np.zeros(len(t))
    for _ in range(14):
        k = int(rng.uniform(0.0, 0.028) * SR)
        cr[k] += rng.uniform(-1, 1)
    cr = bp(cr, 1500, 5000) * np.exp(-t / 0.02)
    x = zeros(0.4)
    mix(x, th / peak(th), 0.0, 0.7)
    mix(x, body / peak(body), 0.0, 0.75)
    mix(x, knock, 0.0, 0.5)
    mix(x, cr / peak(cr), 0.002, 0.3)
    mix(x, sq / peak(sq), 0.008 + 0.01 * rng.random(), 0.45)
    mix(x, np.sin(2 * np.pi * np.cumsum(60 + 60 * np.exp(-t / 0.015)) / SR) * np.exp(-t / 0.05), 0.0, 0.4)  # (the hydrostatic thud)
    x = f(x, "lowpass", 7000)
    x = comp(x, -10.0, 3.0, 0.002, 0.05)
    # a little of it off the ground round the creature (an outdoor slap, not a dry foley close-up)
    mix(x, wet(x[:int(0.15 * SR)], ir(rng, 0.35, 0.08, 2500, 800, taps=((0.06, 0.6),)), 2500, -14.0))
    return norm(fade_out(x, 0.22, 0.4), -1.0)


def flesh_squelch(i):
    rng = np.random.default_rng(2100 + i)
    sq = onset(src("flesh_squelch_*.mp3", i, rng.uniform(0.9, 1.05)), -18.0)
    sq = f(sq[:int(0.9 * SR)], "highpass", 90)
    th = onset(src("flesh_thwack_*.mp3", i + 2, 0.8))
    th = f(gate(th, 0.03, 0.05), "lowpass", 900)
    x = zeros(0.9)
    mix(x, sq / peak(sq), 0.0, 1.0)
    mix(x, th / peak(th), 0.0, 0.45)
    return norm(fade_out(x, 0.55, 0.9), -1.0)


def flesh_kill(i):
    rng = np.random.default_rng(2200 + i)
    b = onset(src("flesh_burst_*.mp3", i, rng.uniform(0.9, 1.05)), -20.0)
    b = f(b[:int(1.4 * SR)], "highpass", 60)
    th = onset(src("flesh_thwack_*.mp3", i + 3, 0.75))
    th = gate(th, 0.06, 0.08)
    t = t_axis(0.5)
    whump = np.sin(2 * np.pi * np.cumsum(70 + 60 * np.exp(-t / 0.02)) / SR) * np.exp(-t / 0.09)
    x = zeros(1.4)
    mix(x, b / rms(b[:int(0.4 * SR)]) * 0.12, 0.0, 1.0)
    mix(x, th / peak(th), 0.0, 0.7)
    mix(x, whump, 0.0, 0.55)
    x = comp(x, -12.0, 3.0, 0.002, 0.1)
    return norm(fade_out(x, 0.9, 1.4), -0.8)


def flesh_chew_loop():
    rng = np.random.default_rng(2300)
    a = src("flesh_chew_*.mp3", 0)
    b = src("flesh_chew_*.mp3", 1)
    x = np.concatenate([a[int(0.2 * SR):int(1.6 * SR)], b[int(0.3 * SR):int(1.7 * SR)]])
    x = f(x, "highpass", 60)
    # flatten the level (a bed, not events), then make it loop: crossfade the end into the start
    hop = int(0.05 * SR)
    env = np.sqrt(np.convolve(x ** 2, np.ones(hop) / hop, "same")) + 1e-4
    x = x / np.maximum(env, np.percentile(env, 60)) * 0.2
    n = len(x)
    xf = int(0.25 * SR)
    loop = x[:n - xf].copy()
    ramp = np.linspace(0.0, 1.0, xf)
    loop[:xf] = x[n - xf:] * np.sqrt(1 - ramp) + x[:xf] * np.sqrt(ramp)
    return norm(loop, -3.0)


def write_wav(path, x):
    x = np.clip(x, -1.0, 1.0)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


# --- demos: the game's playback, offline ----------------------------------------------------

def seat(x):
    """RifleFx.SPACE in the seat: a 12 dB/oct low-pass at 4.5 kHz, +3 dB under 100 Hz."""
    y = f(x, "lowpass", 4500, 2)
    return y + f(y, "lowpass", 100, 2) * 0.4


def demos(dd, shots, stops, clanks, a57, a120, hits, kills, chew):
    os.makedirs(dd, exist_ok=True)
    rng = np.random.default_rng(7)

    def at(dst, take, t, pitch=1.0, db=0.0):
        mix(dst, resample(take, pitch) * 10 ** (db / 20), t)

    for where in ("seat", "outside"):
        out = zeros(12.0)
        # 0.3-2.3 s: both hand guns, 18 a second each, a little out of step
        for g in range(2):
            t = 0.3 + g * 0.021
            last = -1
            while t < 2.3:
                k = (last + 1 + rng.integers(0, len(shots) - 1)) % len(shots)
                last = k
                at(out, shots[k], t, rng.uniform(0.95, 1.03), rng.uniform(-3.0, -1.0))
                if where == "seat":
                    at(out, clanks[rng.integers(0, len(clanks))], t + 0.03, rng.uniform(0.95, 1.05), -16.0)
                t += 1.0 / RATE * rng.uniform(0.97, 1.03)
            at(out, stops[g], t, 1.0, -2.0)
        # 4.0-6.0 s: the 57 mm, 3 a second each
        for g in range(2):
            t = 4.0 + g * 0.16
            while t < 6.0:
                at(out, a57[rng.integers(0, len(a57))], t, rng.uniform(0.97, 1.03), 1.0)
                if where == "seat":
                    at(out, clanks[rng.integers(0, len(clanks))], t + 0.11, 0.72, -10.0)
                t += 1.0 / 3.0
        # 7.5 s: the 120 mm
        at(out, a120[0], 7.5, 1.0, 3.0)
        # 9.5-11 s: a burst into flesh (the rounds landing 0.15 s later): thwacks thinned, the chew bed in
        t = 9.5
        n = 0
        while t < 11.0:
            at(out, shots[n % len(shots)], t, rng.uniform(0.95, 1.03), -3.0)
            if n % 2 == 0:
                at(out, hits[rng.integers(0, len(hits))], t + 0.15, rng.uniform(0.85, 1.15), -6.0 if n < 6 else -10.0)
            if n % 7 == 3:
                at(out, kills[rng.integers(0, len(kills))], t + 0.15, rng.uniform(0.9, 1.1), -4.0)
            t += 1.0 / RATE
            n += 1
        bed = np.tile(chew, 2)[:int(1.4 * SR)]
        bed *= np.minimum(1.0, np.arange(len(bed)) / (0.25 * SR)) * np.minimum(1.0, (len(bed) - np.arange(len(bed))) / (0.3 * SR))
        mix(out, bed, 9.75, 10 ** (-12 / 20))
        y = seat(out) if where == "seat" else out * 10 ** (4.0 / 20)
        y = np.tanh(y * 0.5) / np.tanh(0.5) * 0.7
        p = os.path.join(dd, "guns_%s.wav" % where)
        write_wav(p, y)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", p, "-b:a", "192k", p[:-4] + ".mp3"])
    print("demos ->", dd)


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    shots = [ac36_shot(i) for i in range(6)]
    pops = [ac36_pop(i) for i in range(6)] if MINI_EXPL else []
    lows = [ac36_low(i) for i in range(6)] if MINI_EXPL else []
    singles = [ac36_single(i) for i in range(4)]
    ref = 10 ** (-1.0 / 20) / max(peak(report36(np.random.default_rng(1200 + i))[:int(0.3 * SR)]) for i in range(3))
    stops = [ac36_stop(i, ref) for i in range(3)]
    clanks = [clank_take(i) for i in range(4)]
    a57 = [ac57(i) for i in range(4)]
    a120 = [ac120(i) for i in range(3)]
    hits = [flesh_hit(i) for i in range(8)]
    squelch = [flesh_squelch(i) for i in range(4)]
    kills = [flesh_kill(i) for i in range(4)]
    chew = flesh_chew_loop()
    only = [a.split("=", 1)[1].split(",") for a in sys.argv if a.startswith("--only=")]
    for name, takes in [("ac36_shot", shots), ("ac36_pop", pops), ("ac36_low", lows), ("ac36_single", singles), ("ac36_stop", stops), ("ac36_clank", clanks),
                        ("ac57", a57), ("ac120", a120), ("flesh_hit", hits), ("flesh_squelch", squelch), ("flesh_kill", kills)]:
        if only and name not in only[0]:
            continue  # (--only=ac36_shot,ac36_single: write just those takes)
        for i, x in enumerate(takes):
            write_wav(os.path.join(out, "%s_%d.wav" % (name, i + 1)), x)
    for i in range(3 if not only else 0):
        write_wav(os.path.join(out, "ar_near_%d.wav" % (i + 1)), near36(i))
        write_wav(os.path.join(out, "ar_far_%d.wav" % (i + 1)), far36(i))
    if not only:
        write_wav(os.path.join(out, "flesh_chew_loop.wav"), chew)
    print("takes ->", out, "stop tail peak %.2f" % max(peak(s) for s in stops))
    if "--demo" in sys.argv:
        demos(sys.argv[sys.argv.index("--demo") + 1], shots, stops, clanks, a57, a120, hits, kills, chew)


if __name__ == "__main__":
    main()
