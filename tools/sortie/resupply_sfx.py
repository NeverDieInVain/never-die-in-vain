"""The resupply modules' sounds (scripts/resupply.gd): ElevenLabs sound-effects takes
(node tools/sfx_gen.mjs rs_<name> ...: sound-inbox/sfx_gen/rs_*.mp3) trimmed, faded and levelled
into audio/sfx/rs_<name>_<n>.wav (Sfx picks a take; the 3D players load them by path).

    python tools/sortie/resupply_sfx.py [--report]

One-shots: leading silence trimmed, a 40 ms fade in / 120 ms out, peak-normalised to the level
in LEVELS (dBFS). Loops (rs_pump, rs_beacon): the middle of the take, crossfaded end into start.
--report: each source's length, peak and mean (nothing written).
"""
import os
import re
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "sound-inbox", "sfx_gen")
OUT = os.path.join(ROOT, "audio", "sfx")
# Peak level (dBFS) per sound: the loud ones near full scale, the mechanical ones a little under.
LEVELS = {
    "rs_truck_arrive": -2.0, "rs_servo": -3.0, "rs_clamp": -2.0, "rs_mag_feed": -2.5, "rs_pump": -6.0,
    "rs_whistle": -2.0, "rs_chute": -2.5, "rs_canister_land": -1.5, "rs_canister_crash": -1.0,
    "rs_canister_open": -2.0, "rs_beacon": -9.0,
}
LOOPS = {"rs_pump": 3.0, "rs_beacon": 1.6}  # seconds of loop cut from the middle


def stats(path):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-i", path, "-af", "volumedetect", "-f", "null", "-"],
                       capture_output=True, text=True)
    mx = re.search(r"max_volume: (-?[\d.]+)", r.stderr)
    mn = re.search(r"mean_volume: (-?[\d.]+)", r.stderr)
    du = re.search(r"Duration: (\d+):(\d+):([\d.]+)", r.stderr)
    secs = int(du.group(1)) * 3600 + int(du.group(2)) * 60 + float(du.group(3)) if du else 0.0
    return secs, float(mx.group(1)) if mx else 0.0, float(mn.group(1)) if mn else 0.0


def main():
    report = "--report" in sys.argv
    files = sorted(f for f in os.listdir(SRC) if f.startswith("rs_") and f.endswith(".mp3"))
    for f in files:
        src = os.path.join(SRC, f)
        name = f[:-4]
        base = re.sub(r"_\d+$", "", name)
        secs, peak, mean = stats(src)
        if report:
            print("%-26s %5.2f s  peak %6.1f  mean %6.1f" % (f, secs, peak, mean))
            continue
        lvl = LEVELS.get(base, -3.0)
        dst = os.path.join(OUT, name + ".wav")
        if base in LOOPS:
            ln = LOOPS[base]
            start = max((secs - ln) * 0.5, 0.0)
            af = "atrim=start=%.3f:duration=%.3f,asetpts=PTS-STARTPTS,afade=t=in:d=0.08,afade=t=out:st=%.3f:d=0.08" % (start, ln, ln - 0.08)
        else:
            af = "silenceremove=start_periods=1:start_threshold=-50dB,afade=t=in:d=0.04,areverse,silenceremove=start_periods=1:start_threshold=-60dB,afade=t=in:d=0.12,areverse"
        tmp = dst + ".tmp.wav"
        subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", src, "-af", af, "-ac", "1", "-ar", "44100", tmp], check=True)
        _, p2, _ = stats(tmp)
        gain = lvl - p2
        subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", tmp, "-af", "volume=%.2fdB" % gain, "-c:a", "pcm_s16le", dst], check=True)
        os.remove(tmp)
        s2, p3, m3 = stats(dst)
        print("%-26s -> %s  %.2f s  peak %.1f  mean %.1f" % (f, os.path.relpath(dst, ROOT), s2, p3, m3))


if __name__ == "__main__":
    main()
