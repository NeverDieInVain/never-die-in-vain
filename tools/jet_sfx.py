#!/usr/bin/env python3
"""The hard dash's and the BIG JUMP's jet-engine layers (the Developer 2026-11-11: "more 'jet engine' flying type sound
effects"): ElevenLabs takes (tools/sfx_gen.mjs, sound-inbox/sfx_gen/, each passed by tools/sfx_qc.mjs) -> audio/sfx/jet_*.ogg
for scripts/jet_audio.gd: leading silence cut, a length cap and a fade out, mono 44.1 kHz, loudness matched (TARGET_LUFS,
true peak under -1 dBFS) so the play levels in pilot_mech.gd do the mixing. Prints each take's attack (s from the cut
to its envelope's -6 dB) and its band shares, the objective check beside Gemini's listen.

  python tools/jet_sfx.py [--all]   (the one-shots already made are kept unless --all)

More TSF-Lore sound (2026-11-11): the flight bed's loops (LOOPS) and the units' light / cut one-shots, from the
same QC'd ElevenLabs takes (fb_*, jl_*: SFX_LOOP=1 node tools/sfx_gen.mjs for the loops).
"""
import os
import subprocess
import sys
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "sound-inbox", "sfx_gen")
OUT = os.path.join(ROOT, "audio", "sfx")
TARGET_LUFS = -14.0
# layer: (source takes that passed QC, cap s, fade-out s)
LAYERS = {
    "jet_spool": (["dj_spool_4", "ts_spool_2", "ts_spool_3", "ts_spool_4"], 0.9, 0.35),
    "jet_roar": (["dj_roar_2", "ab_roar_1", "ab_roar_2"], 2.0, 0.3),
    "jet_whine": (["tw_whine_2", "tw_whine_4"], 2.0, 0.3),
    "jet_retro_blast": (["rv_blast_1", "rv_blast_3", "rv_blast_4"], 1.0, 0.35),
    "jet_spooldown": (["dj_spooldown_2", "dj_spooldown_3"], 1.5, 0.4),
    "jet_big_spool": (["bj_spool_1", "bj_spool_2", "bj_spool_3"], 1.2, 0.4),
    "jet_big_launch": (["bj_launch_2", "bj_launch_3", "bj_launch_4"], 3.0, 0.4),
    "jet_big_dive": (["bj_dive_1", "bj_dive_2", "bj_dive_3"], 3.0, 0.4),
    "jet_big_flare": (["bj_flare_1", "bj_flare_2", "bj_flare_3"], 1.5, 0.3),
    # More TSF-Lore sound (the Developer 2026-11-11: "the other modes e.g. noe need similar SFX, a general re-work"):
    # the units lighting (any mode) and cut (C C, landing, out of the air).
    "jet_light": (["jl_light_1", "jl_light_2", "jl_light_3", "jl_light_4"], 1.6, 0.4),
    "jet_cut": (["jl_cut_1", "jl_cut_3"], 1.8, 0.5),
    # Jet swoosh + thrust (the Developer 2026-11-13: the dash's whistle at the start "doesnt sound right"; "a more
    # 'fighter jet flying swoosh' type noise for general flight and a powerful jet thrust sound for the dash"): no
    # turbine whine in any of these (Gemini rejected every take with one; tonal peaks <= 10 dB, the old whine 22 dB).
    "jet_ignite": (["ji_ignite_1"], 1.2, 0.35),  # the dash's wind-up: the afterburner's whump (was jet_spool)
    "jet_thrust": (["jt_thrust_2", "jt_thrust_3", "jt_thrust_4"], 3.0, 0.3),  # the dash's burn (was jet_roar + jet_whine)
    "jet_swoosh": (["js_swoosh_2", "js_swoosh_3", "js_swoosh_4"], 1.5, 0.4),  # a thrust kick in flight (was jet_spool)
    # 2026-11-16 (the Developer: "the distinctive doppler overhead sound of an aircraft wooshing by"): a wingmate passing
    # close and fast (JetAudio._flyby): its own approach, overhead roar and Doppler drop, the peak ~0.6-0.9 s in.
    "jet_flyby": (["fly_by2_2", "fly_by2_4", "fly_by2_3"], 3.0, 0.8),
}
# THE FLIGHT BED (scripts/jet_audio.gd bed()): seamless loops (ElevenLabs' loop flag, then a 0.4 s crossfade of the
# end into the start besides), each one take: [(take, gain dB), ...] mixed -> audio/sfx/<name>.ogg.
LOOPS = {
    # 2026-11-16 (the Developer: the flight "sound like hairdryers a bit ... TSF are basically jet aircraft with legs"):
    # the roar, seat and far loops from real-jet takes (jr_*: deep roar, sub-bass, exhaust crackle; Gemini 8-9/10,
    # 2-3.5 dB swing). Before: fb_roar_1 / fb_seat_1 / fb_roar_1 + air, flat mids, no low end.
    "jet_bed_roar": [("jr_a_1", 0.0)],  # the afterburner's roar and crackle, the sub-bass (outside, and the hull's low end)
    "jet_bed_whine": [("fb_whine_1", 0.0)],  # the turbine's glassy whistle (~3.8 kHz): its pitch is the RPM
    "jet_bed_seat": [("jr_c_3", 0.0)],  # the engines through the airframe (from the seat only)
    # 2026-11-13 (was the whine): the rush of the air over the airframe. Every steady-air ElevenLabs take swelled 25-55 dB
    # (one-shot fly-bys), so a third item (from, to) s rebuilds the take from GRAIN-long grains of its loudest stretch.
    "jet_bed_air": [("fb_air3_1", 0.0, (6.0, 7.5))],
    "jet_bed_far": [("jr_a_4", 0.0), ("tb_whine2_2", -4.0), ("fb_air3_1", -9.0, (6.0, 7.5))],  # another machine's: roar, turbine and a little air
    # 2026-11-16 (the Developer: "the reactive whine of a turbine constantly spinning up and down"; "Whine B" of two
    # offline demos): the turbine's metallic scream, its pitch and level the RPM (JetAudio.bed).
    "jet_bed_turbine": [("tb_whine2_2", 0.0)],
}
XFADE = 0.4
GRAIN = 0.35  # s, Hann grains at half overlap, each levelled, 10 s of them (seeded: the same loop every build)


def grains(x, t0, t1, secs=10.0, sr=44100):
    src = x[int(t0 * sr):int(t1 * sr)]
    g = int(GRAIN * sr)
    w = np.hanning(g)
    rms = np.sqrt(np.mean(src ** 2))
    rnd = np.random.default_rng(7)
    out = np.zeros(int(secs * sr) + g)
    for at in range(0, len(out) - g, g // 2):
        k = rnd.integers(0, len(src) - g)
        seg = src[k:k + g]
        out[at:at + g] += seg * (rms / (np.sqrt(np.mean(seg ** 2)) + 1e-9)) * w
    return out[:int(secs * sr)]


def ff(*a):
    return subprocess.run(["ffmpeg", "-hide_banner", "-y", "-loglevel", "error", *a], check=True, capture_output=True)


def decode(p, sr=44100):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-ac", "1", "-ar", str(sr), "-f", "s16le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.int16).astype(float) / 32768


def report(p):
    x = decode(p)
    env = np.sqrt(np.convolve(x * x, np.ones(441) / 441, mode="same"))  # 10 ms RMS
    pk = env.max() + 1e-9
    att = np.argmax(env >= pk * 0.5) / 44100
    X = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(len(x), 1 / 44100)
    tot = X.sum() + 1e-12
    b = [10 * np.log10(X[(f >= lo) & (f < hi)].sum() / tot + 1e-12) for lo, hi in [(20, 150), (150, 500), (500, 2000), (2000, 8000)]]
    return "%.2fs attack %.2fs | bands <150 %.0f, -500 %.0f, -2k %.0f, -8k %.0f dB" % (len(x) / 44100, att, *b)


tmp = os.path.join(SRC, "_jet_t.wav")
for layer, (takes, cap, fade) in LAYERS.items():
    for n, t in enumerate(takes, 1):
        src = os.path.join(SRC, t + ".mp3")
        ff("-i", src, "-af", "silenceremove=start_periods=1:detection=peak:start_threshold=-40dB,atrim=0:%s,afade=t=in:d=0.01,afade=t=out:st=%s:d=%s" % (cap, cap - fade, fade),
           "-ar", "44100", "-ac", "1", tmp)
        dst = os.path.join(OUT, "%s_%d.ogg" % (layer, n))
        if os.path.exists(dst) and "--all" not in sys.argv:
            continue  # (made already: --all remakes every one)
        ff("-i", tmp, "-af", "loudnorm=I=%s:TP=-1.0:LRA=20:linear=true" % TARGET_LUFS, "-ar", "44100", "-ac", "1", "-c:a", "libvorbis", "-q:a", "5", dst)
        print(os.path.basename(dst).ljust(24), t.ljust(16), report(dst))
os.remove(tmp)

for name, takes in LOOPS.items():
    mix = None
    for t, g, *span in takes:
        x = decode(os.path.join(SRC, t + ".mp3"))
        x = (grains(x, *span[0]) if span else x) * 10 ** (g / 20)
        mix = x if mix is None else mix[: min(len(mix), len(x))] + x[: min(len(mix), len(x))]
    c = int(XFADE * 44100)
    k = np.linspace(0.0, 1.0, c)
    y = mix[: len(mix) - c].copy()
    y[:c] = mix[:c] * np.sqrt(k) + mix[len(mix) - c:] * np.sqrt(1.0 - k)  # (the tail runs on into the head)
    pcm = (np.clip(y, -1, 1) * 32767).astype(np.int16).tobytes()
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ar", "44100", "-ac", "1", "-i", "-", tmp], input=pcm, check=True)
    dst = os.path.join(OUT, name + ".ogg")
    ff("-i", tmp, "-af", "loudnorm=I=%s:TP=-1.0:LRA=20:linear=true" % TARGET_LUFS, "-ar", "44100", "-ac", "1", "-c:a", "libvorbis", "-q:a", "5", dst)
    print(os.path.basename(dst).ljust(24), "+".join(t[0] for t in takes).ljust(24), report(dst))
os.remove(tmp)
