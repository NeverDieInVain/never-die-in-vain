"""The cockpit death sounds from the ElevenLabs layers (tools/sfx_gen.mjs, sound-inbox/sfx_gen/):
  hull_bang_1..4    a huge blow on the armoured hull, heard from inside (the crush: bangs in the dark)
  crush_metal_1..3  the cockpit caving in: groaning, shrieking, grinding steel (the crush's implosion)
  screen_burst_1..3 a video display bursting under a blow: pop, crunch, the whine dying into static (the crush)
  spark_burst_1..3  an electrical short crackling out of a broken console
  sd_slam_1..2      the self-destruct going off right under the pilot (the flash, then black)
  eaten_m/f_N       generic screams of horror while being eaten (no character's voice); gurgle_m/f_N the
                    choking, gargling end; soldier_chew_N, hatch_strain_N (the Soldier-class squeezing in)
into audio/sfx/ as mono 44.1 kHz Ogg Vorbis, trimmed, faded and levelled to a -1 dBFS peak.
Run from the repo root:  python tools/sfx_deaths.py [names...]
"""
import re
import subprocess
import sys

SRC = "sound-inbox/sfx_gen"
LEAD = "silenceremove=start_periods=1:start_threshold=-40dB,"  # (no dead air before a scream)
OUT = "audio/sfx"
# name: (takes kept, keep seconds, fade-out seconds, extra filter). Dropped in QC (the gpt-room's Gemini,
# 2026-10-09): hull_bang 3, 4 (boxy / hollow, no mass), crush_metal 2 (thin friction whine), glass_crack 2
# (a gravel crunch, no spark); eaten_m 5 (melodramatic), gurgle_m 2 (cartoonish), gurgle_f 1 (a cough);
# then glass_crack itself (the displays are video screens, not glass: screen_burst).
SOUNDS = {
    "hull_bang": ([1, 2], 1.4, 0.5, "lowshelf=f=120:g=4,"),  # (a touch more weight in the body of the blow)
    "crush_metal": ([1, 3], 3.4, 0.6, ""),
    "screen_burst": ([1, 2, 3], 1.3, 0.35, ""),
    "spark_burst": ([1, 2, 3], 0.9, 0.25, ""),
    "sd_slam": ([1, 2], 2.0, 0.6, "lowshelf=f=90:g=3,"),
    # The generic being-eaten vocal pool (tools/eaten_vox_gen.sh): no character's voice, by gender.
    "eaten_m": ([1, 2, 3, 4, 6], 3.4, 0.35, LEAD),
    "eaten_f": ([1, 2, 3, 4, 5, 6], 3.4, 0.35, LEAD),
    "gurgle_m": ([1, 3, 4], 2.4, 0.3, LEAD),
    "gurgle_f": ([2, 3, 4], 2.4, 0.3, LEAD),
    "soldier_chew": ([1, 2, 3], 1.9, 0.3, ""),  # (the Soldier-class at the pilot's legs)
    "hatch_strain": ([1, 2], 2.4, 0.5, ""),  # (its bulk forced in through the hatch frame)
}
SRC_NAME = {"eaten_m": "vox_eaten_m", "eaten_f": "vox_eaten_f", "gurgle_m": "vox_gurgle_m", "gurgle_f": "vox_gurgle_f"}


def peak_db(path: str, pre: str) -> float:
    r = subprocess.run(["ffmpeg", "-hide_banner", "-i", path, "-af", pre + "volumedetect", "-f", "null", "-"],
                       capture_output=True, text=True)
    return float(re.search(r"max_volume: (-?[0-9.]+) dB", r.stderr).group(1))


ONLY = sys.argv[1:]  # (names to (re)make; none: all)
for name, (takes, keep, fade, pre) in SOUNDS.items():
    if ONLY and name not in ONLY:
        continue
    for k in takes:
        src = "%s/%s_%d.mp3" % (SRC, SRC_NAME.get(name, name), k)
        gain = -1.0 - peak_db(src, pre)
        af = "aresample=44100,%satrim=0:%.2f,afade=t=out:st=%.2f:d=%.2f,volume=%.1fdB,alimiter=limit=0.89" % (
            pre, keep, keep - fade, fade, gain)
        dst = "%s/%s_%d.ogg" % (OUT, name, k)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", src, "-af", af, "-ac", "1", "-ar", "44100",
                        "-c:a", "libvorbis", "-q:a", "5", dst], check=True)
        print("wrote %s (%+.1f dB)" % (dst, gain))
