"""The 120 mm slug's sounds (the Developer 2026-10-25: "basically the elephant gun of TSF weapons. Needs a matching
sound effect"; "it's still making that weird explosion sound effect, but it sounds so out of sync"). No explosion
layer anywhere: the slug is a kinetic dart.

  slug120_1..3      THE REPORT, the biggest gun in the game, its transient on sample 0 (the shot's own frame):
                    CRACK (a long 4.5 ms N-wave and a 2-6 kHz supersonic spike) over a THUMP an octave under the
                    old 120 (a 52 -> 20 Hz swept sine, saturated so small speakers hear its harmonics, a 45-160 Hz
                    chest punch), the generated tank gun's first half second for real air (peak-aligned: its
                    pre-roll cut, so nothing lags the muzzle flash), the SHOVE (the breech slamming back and the case
                    clanging out, 0.16 s on), and a long rolling TAIL off the hills (a dark terrain reverb, a
                    generated cannon echo). 3.2 s.
  slug120_hit_1..4  THE HIT, played on the step the dart strikes (Weapons._slug_in): its WHIP-CRACK arriving (the
                    generated supersonic pass's crack, peak-aligned, and a short N-wave), the kinetic THUD (the
                    generated tungsten-into-armour hit, a 75 -> 32 Hz sub knock) and the CRUNCH of chitin. 1.1 s.

Sources (node tools/sfx_gen.mjs, ElevenLabs sound generation, 2026-10-25, sound-inbox/sfx_gen/): slug120_src (tank
cannon, one APFSDS round), slug120_mech (breech + case), slug120_hit (dart into an armoured creature), slug120_whip
(a supersonic round passing); the older ac120_src / gun_boom_tail / crush_metal; synthesis from make_autocannon.py.
Needs numpy + scipy, ffmpeg on PATH.
Usage: python tools/make_slug120.py <out_dir> [--demo <demo_dir>]   then copy <out>/*.wav to audio/sfx/.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_autocannon import (SR, src, f, bp, t_axis, zeros, mix, peak, norm, onset, gate, fade_out, resample, comp,  # noqa: E402
                             crack, thump, ir, wet, boom, echo_layer, write_wav, seat)


def at_peak(x, pre=0.002):
    """The take from just before its loudest sample: a generated clip's pre-roll (breath, rustle, a lead-in) cut so
    its transient lands on sample 0, the frame the game plays it on."""
    i = int(np.argmax(np.abs(x[:int(0.6 * SR)])))
    return x[max(i - int(pre * SR), 0):]


def shove(rng, i):
    """The breech slamming back on its recoil and the case clanging out: the generated take, gated, darkened."""
    m = onset(src("slug120_mech_*.mp3", i, rng.uniform(0.9, 0.98)), -20.0)
    m = bp(gate(m, 0.18, 0.12), 90, 6000)
    t = t_axis(0.4)
    # the frame taking the blow: low steel modes ringing (a TSF's forearm, not a rifle's)
    hull = sum(np.sin(2 * np.pi * fq * t + rng.random() * 6) * np.exp(-t / tk) * g
               for fq, tk, g in ((rng.uniform(92, 104), 0.16, 0.8), (rng.uniform(141, 153), 0.12, 0.5), (rng.uniform(203, 219), 0.08, 0.3)))
    x = zeros(0.9)
    mix(x, m / peak(m), 0.0, 0.8)
    mix(x, hull, 0.0, 0.45)
    return x


def report(i):
    rng = np.random.default_rng(2500 + i)
    th = thump(rng, rng.uniform(50, 55), rng.uniform(19, 22), 0.24, 0.12, 45.0, 160.0, "ac120_src_*.mp3", 0.7, 0.3)
    cr = crack(rng, rng.uniform(4.2, 4.8), 0.013, 0.65)
    spike = crack(rng, 0.9, 0.005, 2.2)
    real = at_peak(src("slug120_src_*.mp3", i, rng.uniform(0.94, 1.0)))
    real = f(gate(real, 0.35, 0.25), "highpass", 35)
    x = zeros(3.2)
    mix(x, th, 0.0, 1.0)
    mix(x, cr / peak(cr), 0.0, 0.8)
    mix(x, spike / peak(spike), 0.0, 0.9)
    mix(x, real / peak(real), 0.0, 0.95)
    d = x[:int(0.5 * SR)].copy()
    mix(x, boom(rng, 1.8, 0.45, 180.0, 0.15, -7.0, d), 0.012, 0.5)  # (the report off the ground: no blast in it)
    mix(x, wet(d, ir(rng, 2.8, 0.7, 1600, 450), 2200, -8.0))
    mix(x, echo_layer(rng, 3.0), 0.14, 0.38)
    mix(x, shove(rng, (0, 0, 2)[i]), rng.uniform(0.15, 0.18), 0.32)  # (mech_2 under take 2 read as a synthetic warble: QC)
    x = x + f(x, "lowpass", 80, 2) * 0.35  # (the chest: the pressure wave)
    x = comp(x, -15.0, 4.5, 0.002, 0.16)
    return norm(fade_out(x, 2.2, 3.2), -0.3)


def hit(i):
    rng = np.random.default_rng(2600 + i)
    whip = at_peak(src("slug120_whip_*.mp3", (0, 2)[i % 2], rng.uniform(0.95, 1.05)), 0.001)  # (whip_2 failed QC: a clank)
    whip = f(gate(whip, 0.025, 0.03), "highpass", 1400)
    nw = zeros(0.02)
    n = int(rng.uniform(1.6, 2.2) / 1000.0 * SR)
    nw[:n] = np.linspace(1.0, -1.0, n)
    thud = at_peak(src("slug120_hit_*.mp3", i, rng.uniform(0.9, 0.98)), 0.003)
    thud = gate(thud, 0.25, 0.2)
    t = t_axis(0.5)
    fr = 32 + 43 * np.exp(-t / 0.05)
    sub = np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.exp(-t / 0.13) * np.minimum(1.0, t / 0.001)
    crunch = onset(src("crush_metal_*.mp3", i, rng.uniform(1.05, 1.2)), -20.0)
    crunch = bp(gate(crunch, 0.06, 0.08), 300, 5000)
    x = zeros(1.1)
    mix(x, whip / peak(whip), 0.0, 0.45)
    mix(x, nw, 0.0, 0.35)
    mix(x, thud / peak(thud), 0.006, 1.0)
    mix(x, sub, 0.006, 0.45)
    mix(x, crunch / peak(crunch), 0.012, 0.45)
    x = comp(x, -12.0, 3.5, 0.002, 0.1)
    return norm(fade_out(x, 0.6, 1.1), -0.5)


def demo(dd, reps, hits):
    """Three shots as the game plays them, in the seat and outside: the report, the hit 0.2 s later (220 m)."""
    os.makedirs(dd, exist_ok=True)
    for where in ("seat", "outside"):
        out = zeros(8.0)
        for k in range(3):
            t0 = 0.3 + k * 2.5
            mix(out, reps[k % len(reps)], t0, 10 ** (6.0 / 20) * 0.5)
            mix(out, hits[k % len(hits)], t0 + 0.2, 10 ** (-3.0 / 20) * 0.5)
        y = seat(out) if where == "seat" else out
        y = np.tanh(y * 0.8) / np.tanh(0.8) * 0.8
        write_wav(os.path.join(dd, "slug120_%s.wav" % where), y)
    print("demo ->", dd)


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    reps = [report(i) for i in range(3)]
    hits = [hit(i) for i in range(4)]
    for name, takes in (("slug120", reps), ("slug120_hit", hits)):
        for i, x in enumerate(takes):
            write_wav(os.path.join(out, "%s_%d.wav" % (name, i + 1)), x)
    print("takes ->", out)
    if "--demo" in sys.argv:
        demo(sys.argv[sys.argv.index("--demo") + 1], reps, hits)


if __name__ == "__main__":
    main()
