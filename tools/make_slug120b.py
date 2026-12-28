"""The 120 mm's second set of sounds, for 0.7.6 (the Developer 2026-12-15: "beef up the 120mm with a better explosion
effect and sound effect"). The first set (slug120_1..3, slug120_hit_1..4: tools/make_slug120.py) stays on disk and plays
with --slugfx=old. What it lacked, measured: ~90 % of the report was under 80 Hz (small speakers hear only the crack),
its body sat 17 dB under its peak, and the hit had no explosion at all.

  slug120b_1..3       THE REPORT: the same N-wave crack on sample 0, a lower and longer thump, a newly generated tank gun
                      held for its full blast, the 90-400 Hz chest band brought up, all driven into a soft clip so the
                      first 150 ms are dense, then the old set's breech and rolling tail. 3.4 s.
  slug120_boom_1..4   THE STRIKE: a shell burst, its crack on sample 0 so it's heard on the step the round lands (Sfx,
                      never ExplosionAudio's distance delay), a sub drop, the fireball's crackle, dirt raining. 2.4 s.
  slug120_clang_1..2  THE STRIKE ON ARMOUR: the same burst under a big steel clang (a Destroyer-class's crest). 1.8 s.
  slug120_near_1..3   other machines' reports (GunAudio's "slug120" family): near with a slapback,
  slug120_far_1..3    far dull, the crack gone, rolling.

Sources (node tools/sfx_gen.mjs, 2026-12-15, sound-inbox/sfx_gen/, not committed): slug120b_src, slug120b_boom,
slug120b_armour, slug120b_debris; the older slug120_mech, gun_boom_tail, ac57_src, ac120_src. Needs numpy + scipy, ffmpeg.
Usage: python tools/make_slug120b.py <out_dir> [--demo <demo_dir>]   then copy <out>/*.wav to audio/sfx/.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_autocannon import (SR, src, f, bp, t_axis, zeros, mix, peak, norm, onset, gate, fade_out, comp,  # noqa: E402
                             crack, thump, ir, wet, boom, echo_layer, write_wav, seat)
from make_slug120 import at_peak, shove  # noqa: E402


def drive(x, k):
    """Into a soft clip: the body comes up to the peak (dense, not just loud)."""
    x = x / peak(x)
    return np.tanh(x * k) / np.tanh(k)


def sub_drop(hi, lo, tau, sec):
    t = t_axis(sec)
    fr = lo + (hi - lo) * np.exp(-t / (tau * 0.5))
    s = np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.exp(-t / tau) * np.minimum(1.0, t / 0.001)
    return np.tanh(s * 2.5) / np.tanh(2.5)


def blast(i):
    """The gun's own blast, dry: what the near and far takes are made from too."""
    rng = np.random.default_rng(7600 + i)
    x = zeros(1.6)
    real = at_peak(src("slug120b_src_*.mp3", i, rng.uniform(0.96, 1.04)))
    real = f(gate(real, 0.5, 0.3), "highpass", 32)
    old = at_peak(src("slug120_src_*.mp3", i, rng.uniform(0.9, 0.96)))
    old = f(gate(old, 0.3, 0.2), "highpass", 60)
    th = thump(rng, rng.uniform(58, 64), rng.uniform(20, 23), 0.3, 0.16, 70.0, 260.0, "ac120_src_*.mp3", 0.8, 0.35)
    cr = crack(rng, rng.uniform(4.6, 5.2), 0.018, 0.6)
    grit = bp(rng.standard_normal(int(0.5 * SR)), 350, 2600) * np.exp(-t_axis(0.5) / 0.07)  # (the gas tearing out of the brake)
    mix(x, th / peak(th), 0.0, 0.9)
    mix(x, real / peak(real), 0.0, 1.0)
    mix(x, old / peak(old), 0.0, 0.7)
    mix(x, bp(real, 90, 420) / peak(bp(real, 90, 420)), 0.0, 0.7)
    mix(x, grit / peak(grit), 0.001, 0.4)
    x = drive(x, 2.4)
    mix(x, cr / peak(cr), 0.0, 0.75)
    return x, rng


def report(i):
    d, rng = blast(i)
    x = zeros(3.4)
    mix(x, d, 0.0, 1.0)
    head = d[:int(0.5 * SR)].copy()
    mix(x, boom(rng, 2.0, 0.5, 220.0, 0.15, -6.0, head), 0.012, 0.45)
    mix(x, wet(head, ir(rng, 3.0, 0.8, 1900, 520), 2600, -7.0))
    mix(x, echo_layer(rng, 3.1), 0.14, 0.42)
    mix(x, shove(rng, (0, 0, 2)[i]), rng.uniform(0.17, 0.2), 0.3)
    x = comp(x, -13.0, 3.0, 0.004, 0.18)
    return norm(fade_out(drive(x, 1.3), 2.3, 3.4), -0.3)


def burst(i, rng):
    """A shell burst with its crack on sample 0."""
    x = zeros(2.4)
    real = at_peak(src("slug120b_boom_*.mp3", (0, 2, 3, 1)[i % 4], rng.uniform(0.94, 1.03)), 0.001)
    under = at_peak(src("slug120b_boom_*.mp3", (2, 0, 0, 2)[i % 4], rng.uniform(0.8, 0.86)), 0.001)
    real = f(gate(real, 0.7, 0.5), "highpass", 30)
    under = f(gate(under, 0.35, 0.3), "lowpass", 1400)
    t = t_axis(0.9)
    fire = bp(rng.standard_normal(len(t)), 250, 2200) * np.exp(-t / 0.16)  # (the fireball tearing: irregular, not a hiss)
    fire *= 0.4 + 0.6 * np.clip(f(np.abs(rng.standard_normal(len(t))), "lowpass", 45) * 2.2, 0.0, 1.6)
    n = int(0.0024 * SR)
    nw = np.linspace(1.0, -1.0, n)
    mix(x, real / peak(real), 0.0, 1.0)
    mix(x, under / peak(under), 0.004, 0.65)
    mix(x, sub_drop(72, 27, 0.22, 1.2), 0.002, 0.6)
    mix(x, fire / peak(fire), 0.004, 0.4)
    x = drive(x, 2.2)
    mix(x, nw, 0.0, 0.5)
    return x


def strike(i):
    rng = np.random.default_rng(7700 + i)
    x = burst(i, rng)
    deb = src("slug120b_debris_*.mp3", 0, rng.uniform(0.95, 1.15))
    deb = f(onset(deb, -30.0)[:int(1.9 * SR)], "highpass", 220)
    mix(x, deb / peak(deb), 0.32, 0.13)
    mix(x, wet(x[:int(0.4 * SR)], ir(rng, 1.8, 0.4, 1800, 600), 2400, -12.0))
    x = comp(x, -12.0, 2.5, 0.004, 0.14)
    return norm(fade_out(x[:int(2.4 * SR)], 1.3, 2.4), -0.5)


def clang(i):
    rng = np.random.default_rng(7800 + i)
    x = burst(i, rng)[:int(1.8 * SR)] * 0.8
    arm = at_peak(src("slug120b_armour_*.mp3", i, rng.uniform(0.86, 0.94)), 0.001)
    ring = onset(src("crush_metal_*.mp3", i, rng.uniform(0.8, 0.9)), -20.0)
    ring = bp(gate(ring, 0.12, 0.2), 400, 6000)
    mix(x, arm / peak(arm), 0.0, 1.0)
    mix(x, ring / peak(ring), 0.008, 0.35)
    x = comp(drive(x, 1.6), -12.0, 2.5, 0.004, 0.14)
    return norm(fade_out(x, 1.0, 1.8), -0.5)


def distant(i, far):
    d, rng = blast(i)
    x = zeros(2.6 if far else 2.0)
    if far:
        d = f(d, "lowpass", 850)
        mix(x, d / peak(d), 0.0, 0.7)
        w = wet(d, ir(rng, 2.4, 0.75, 1100, 420), 1200, -3.0)
        mix(x, w, 0.02, 1.0)
        mix(x, echo_layer(rng, 2.4), 0.1, 0.5)
        x = f(x, "highpass", 45)
    else:
        mix(x, f(d, "highpass", 45), 0.0, 1.0)
        mix(x, f(d, "lowpass", 1800), rng.uniform(0.11, 0.15), 0.3)
        mix(x, wet(d[:int(0.4 * SR)], ir(rng, 1.8, 0.5, 2000, 600), 2400, -9.0))
    x = comp(x, -13.0, 3.0, 0.003, 0.14)
    return norm(fade_out(x, len(x) / SR * 0.55), -0.6)


def demo(dd, sets):
    """Old, then new, as the game plays them: three shots 2.5 s apart, the hit 0.2 s after each (220 m)."""
    os.makedirs(dd, exist_ok=True)
    for where in ("seat", "outside"):
        out = zeros(17.0)
        for s, (reps, hits, hit_db) in enumerate(sets):
            for k in range(3):
                t0 = 0.3 + s * 8.3 + k * 2.5
                mix(out, reps[k % len(reps)], t0, 10 ** (6.0 / 20) * 0.4)
                mix(out, hits[k % len(hits)], t0 + 0.2, 10 ** (hit_db / 20) * 0.4)
        y = seat(out) if where == "seat" else out
        y = np.tanh(y * 0.8) / np.tanh(0.8) * 0.8
        write_wav(os.path.join(dd, "slug120_old_then_new_%s.wav" % where), y)
    print("demo ->", dd)


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    made = {"slug120b": [report(i) for i in range(3)], "slug120_boom": [strike(i) for i in range(4)],
            "slug120_clang": [clang(i) for i in range(2)],
            "slug120_near": [distant(i, False) for i in range(3)], "slug120_far": [distant(i, True) for i in range(3)]}
    for name, takes in made.items():
        for i, x in enumerate(takes):
            write_wav(os.path.join(out, "%s_%d.wav" % (name, i + 1)), x)
    print("takes ->", out)
    if "--demo" in sys.argv:
        import make_slug120 as m1
        demo(sys.argv[sys.argv.index("--demo") + 1],
             [([m1.report(i) for i in range(3)], [m1.hit(i) for i in range(4)], -3.0), (made["slug120b"], made["slug120_boom"], -1.0)])


if __name__ == "__main__":
    main()
