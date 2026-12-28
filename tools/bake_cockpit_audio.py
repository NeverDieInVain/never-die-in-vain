"""Bake the cockpit synth (scripts/cockpit_audio.gd, the live per-sample GDScript synth) into WAVs that Godot's
own mixer plays (scripts/cockpit_baked.gd): the same maths, sample for sample, run once offline.

  python tools/bake_cockpit_audio.py

Writes audio/cockpit_baked/*.wav (mono, 16-bit, 22050 Hz: the synth's own RATE, so Godot resamples them exactly
as it resampled the generator) and scripts/cockpit_baked_data.gd (each file's peak scale and the variant tables).
Deterministic (seeded): re-running gives the same files.

THE BED (bed_*.wav): every noise the synth filtered out of its one white-noise stream, as seamless loops of
BED_S seconds made from ONE periodic white sequence (each filter run over several periods and the last one kept:
a stable filter's steady state on a periodic input is exactly periodic, so the loops are seamless). Played in
sync (one AudioStreamSynchronized) they keep the correlations the synth had between its layers (the roar's
lp2 + brown, the wind's hp + lp1 + whistle, the bombing's brown + lp2, the slam's white + brown):
  white, brown (the clamped leaky integrator), hp (the wind's high-pass), bp (the breathing's band),
  lp1_<k> / lp2_<k> (the one- and two-pole low-passes at CUTOFFS[k]: the roar's and wind's filter sweep is a
  per-frame crossfade between the two nearest), wh_<k> (the whistle's state-variable band-pass at WHISTLE_FC[k]).
ONE-SHOTS: the hull thumps' tones (thump_*, boom_lo_*, boom_hi_*, gun_*, heart_*: each the synth's own decaying
sine at unit amplitude, a few pitches of the random kinds; their noise rides the bed's white layer), the radio squelch click and static
burst, the HAF tones. LOOPS: the laser alarms (caution, warning, the exposed / blocked warble), the
self-destruct klaxon, the charge whine's sine and the roar's low hum (pitched per frame).
"""
import os
import wave
import numpy as np
from scipy.signal import lfilter

RATE = 22050
DT = 1.0 / RATE
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "audio", "cockpit_baked")
DATA = os.path.join(ROOT, "scripts", "cockpit_baked_data.gd")
BED_S = 6.0
PERIODS = 5  # the filters run over this many periods of the white loop; the last one is kept
CUTOFFS = [0.02, 0.031, 0.048, 0.075, 0.116, 0.18, 0.28]  # the roar / wind low-pass coefficient (synth: 0.02 + thr*0.12 + surge*0.1)
WHISTLE_FC = [220.0, 315.0, 452.0, 648.0, 928.0, 1330.0, 1900.0]  # the whistle's centre (synth: 220 + air*7, to 1900 Hz)
THUMP_F = [45.0, 49.0, 53.0, 57.0, 61.0, 65.0]  # thump(): 45 + randf()*20 Hz
BOOM_LO_F = [30.0, 32.7, 35.3, 38.0]  # boom(): 30 + randf()*8
BOOM_HI_F = [55.0, 60.0, 65.0, 70.0]  # boom(): 55 + randf()*15
GUN_CALS = [1.8, 2.4]  # gun(): the 57 mm and the 120 mm (the 36 mm's thump was retired 2026-10-16)

rng = np.random.default_rng(87036)
scales = {}


def write(name, x, peak=0.99):
    x = np.asarray(x, dtype=np.float64)
    pk = float(np.max(np.abs(x))) if len(x) else 0.0
    sc = pk / peak if pk > 0 else 1.0
    y = np.clip(np.round(x / sc * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(y.tobytes())
    scales[name] = sc  # the synth's value = file sample * sc


def periodic(b, a, x):
    """A linear filter's periodic steady state on the periodic input x (one period)."""
    y = lfilter(b, a, np.tile(x, PERIODS))
    return y[-len(x):]


def lp(c):
    return [c], [1.0, -(1.0 - c)]


def bake_bed():
    n = int(BED_S * RATE)
    w = rng.random(n) * 2.0 - 1.0  # randf() * 2 - 1
    write("bed_white", w, 1.0)
    # brown = clampf(brown * 0.995 + white * 0.04, -1, 1): not linear (the clamp), so run it until a period repeats
    br = 0.0
    out = np.zeros(n)
    for _ in range(PERIODS):
        for i in range(n):
            br = br * 0.995 + w[i] * 0.04
            br = 1.0 if br > 1.0 else (-1.0 if br < -1.0 else br)
            out[i] = br
    write("bed_brown", out)
    write("bed_hp", periodic([0.97, -0.97], [1.0, -0.97], w))  # hp = 0.97 * (hp + white - hp_prev)
    b1 = periodic(*lp(0.25), w)
    b2 = periodic(*lp(0.25), b1)
    write("bed_bp", b1 - b2)  # the breath: _bp - _bp2
    for k, c in enumerate(CUTOFFS):
        l1 = periodic(*lp(c), w)
        write("bed_lp1_%d" % k, l1)
        write("bed_lp2_%d" % k, periodic(*lp(c), l1))
    for k, fc in enumerate(WHISTLE_FC):
        # wl += f*wb; wb += f*(white - wl - 0.7*wb)  ->  WB/W = f(1 - z^-1) / (1 - (1+c) z^-1 + (c + f^2) z^-2)
        f = 2.0 * np.sin(np.pi * fc / RATE)
        c = 1.0 - 0.7 * f - f * f
        write("bed_wh_%d" % k, periodic([f, -f], [1.0, -(1.0 + c), c + f * f], w))


def thump_wave(freq, decay):
    """A thump's tone at unit amplitude: ph += step; sin(ph) * amp; amp *= 1 - decay*dt, until amp < 0.003 (the
    synth's cut, at a full-strength thump). Its noise (white * nz * amp) isn't baked here: the synth drew it from the
    same white sample as everything else, so every thump ringing added its noise to the one stream coherently. The
    baked synth does the same: the bed's white layer turned up by the thumps' summed noise envelopes, per frame."""
    n = int(np.ceil(np.log(0.003) / np.log(1.0 - decay * DT)))
    i = np.arange(1, n + 1)
    ph = i * DT * freq * 2.0 * np.pi
    amp = (1.0 - decay * DT) ** np.arange(n)
    return np.sin(ph) * amp


def bake_thumps():
    for k, f in enumerate(THUMP_F):
        write("thump_%d" % k, thump_wave(f, 9.0), 1.0)
    for k, f in enumerate(BOOM_LO_F):
        write("boom_lo_%d" % k, thump_wave(f, 1.6), 1.0)
    for k, f in enumerate(BOOM_HI_F):
        write("boom_hi_%d" % k, thump_wave(f, 7.0), 1.0)
    for cal in GUN_CALS:
        write("gun_%d_0" % round(cal * 10), thump_wave(48.0 / cal + 22.0, 16.0 / cal), 1.0)
    write("heart_lub_0", thump_wave(52.0, 14.0), 1.0)
    write("heart_dub_0", thump_wave(46.0, 16.0), 1.0)


def square(f, n, t0=0.0):
    t = t0 + np.arange(1, n + 1) * DT
    return np.sign(np.sin(t * 2.0 * np.pi * f))


def bake_alarms():
    # level 1 (caution): 880 Hz square * 0.6 for 0.09 s of every 0.7 s
    n = int(round(0.7 * RATE))
    bt = np.arange(1, n + 1) * DT
    write("alarm_caution", np.where(np.fmod(bt, 0.7) < 0.09, square(880.0, n) * 0.6, 0.0), 1.0)
    # level 2 (warning): 1250 Hz square, 0.11 s on / 0.11 s off
    n = int(round(0.22 * RATE * 10))  # (ten cycles: 0.22 s isn't a whole number of samples)
    bt = np.arange(1, n + 1) * DT
    write("alarm_warning", np.where(np.fmod(bt, 0.22) < 0.11, square(1250.0, n), 0.0), 1.0)
    # the warble: 1500 / 1100 Hz (exposed, a 0.12 s cycle) or at 0.65 of the rate and 0.85 of the pitch (blocked)
    for name, k, cycles in [("alarm_exposed", 1.0, 1), ("alarm_blocked", 0.65, 13)]:
        pitch = 0.85 + (1.0 - 0.85) * (k - 0.65) / (1.0 - 0.65)
        n = int(round(cycles * 0.12 / k * RATE))
        wp = 0.0
        op = 0.0
        out = np.zeros(n)
        for i in range(n):
            wp = (wp + DT * k / 0.12) % 1.0
            f = (1500.0 if wp < 0.5 else 1100.0) * pitch
            op = (op + DT * f) % 1.0
            out[i] = 1.0 if op < 0.5 else -1.0
        write(name, out, 1.0)
    # the self-destruct klaxon: 620 / 880 Hz square, 0.25 s each
    n = int(round(0.5 * RATE))
    ph = np.arange(1, n + 1) * DT
    t = ph
    fq = np.where(np.fmod(ph, 0.5) < 0.25, 620.0, 880.0)
    write("klaxon", np.sign(np.sin(t * 2.0 * np.pi * fq)), 1.0)
    # sines for the charge whine (1000 Hz) and the roar's hum (50 Hz), pitched per frame; one second each
    t = np.arange(RATE) * DT
    write("sine_1000", np.sin(t * 2.0 * np.pi * 1000.0), 1.0)
    write("sine_50", np.sin(t * 2.0 * np.pi * 50.0), 1.0)


def bake_radio_and_tones():
    # the squelch: the hp noise (the wind's high-pass) for 0.018 s (key-up click) / 0.45 s (static burst)
    n = int(0.6 * RATE)
    w = rng.random(n) * 2.0 - 1.0
    hp = lfilter([0.97, -0.97], [1.0, -0.97], w)
    write("squelch_click", hp[:int(np.ceil(0.018 * RATE))])
    write("squelch_burst", hp[100:100 + int(np.ceil(0.45 * RATE))])
    tones = {"deny": [[0.0, 0.13, 310.0], [0.19, 0.13, 310.0]], "on": [[0.0, 0.09, 660.0], [0.12, 0.16, 990.0]],
             "auth": [[0.0, 0.08, 520.0], [0.11, 0.08, 660.0], [0.22, 0.14, 880.0]], "off": [[0.0, 0.09, 990.0], [0.12, 0.14, 660.0]]}
    for kind, blips in tones.items():
        last = max(b[0] + b[1] for b in blips)
        n = int(np.ceil(last * RATE)) + 1
        tt = np.arange(1, n + 1) * DT
        out = np.zeros(n)
        for b in blips:
            on = (tt >= b[0]) & (tt < b[0] + b[1])
            out[on] = np.sign(np.sin(tt[on] * 2.0 * np.pi * b[2]))
        write("tone_" + kind, out, 1.0)


def write_data():
    lines = [
        "## Generated by tools/bake_cockpit_audio.py: do not edit. Each baked file's scale (the synth's value =",
        "## the file's sample * SCALE) and the variant tables the files were baked at.",
        "",
        "const CUTOFFS := %s" % repr(CUTOFFS),
        "const WHISTLE_FC := %s" % repr(WHISTLE_FC),
        "const THUMP_F := %s" % repr(THUMP_F),
        "const BOOM_LO_F := %s" % repr(BOOM_LO_F),
        "const BOOM_HI_F := %s" % repr(BOOM_HI_F),
        "const GUN_CALS := %s" % repr(GUN_CALS),
        "const SCALE := {",
    ]
    for k in sorted(scales):
        lines.append('\t"%s": %.9g,' % (k, scales[k]))
    lines.append("}")
    with open(DATA, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    bake_bed()
    bake_thumps()
    bake_alarms()
    bake_radio_and_tones()
    write_data()
    print("baked %d files into %s" % (len(scales), OUT))
