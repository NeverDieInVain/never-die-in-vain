#!/usr/bin/env python3
"""The 8-ball table's sounds: sound-inbox/sfx_gen/pool_*.mp3 (ElevenLabs, tools/sfx_gen.mjs) ->
audio/pool/*.wav: leading silence cut, a length cap and a fade, mono 44.1 kHz, peak at -1 dBFS
(the table plays them quieter by impact speed: scripts/pool_table.gd).

  python tools/pool_sfx.py
"""
import glob
import os
import re
import subprocess

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CAPS = {"pool_click": 0.35, "pool_break": 1.5, "pool_cue": 0.35, "pool_cushion": 0.4, "pool_pocket": 1.1, "pool_chalk": 0.8}

out_dir = os.path.join(ROOT, "audio", "pool")
os.makedirs(out_dir, exist_ok=True)
tmp = os.path.join(out_dir, "_t.wav")
for f in sorted(glob.glob(os.path.join(ROOT, "sound-inbox", "sfx_gen", "pool_*.mp3"))):
    name = os.path.basename(f)[:-4]
    cap = CAPS[name.rsplit("_", 1)[0]]
    raw = subprocess.run(["ffmpeg", "-i", f, "-af", "volumedetect", "-f", "null", "-"], capture_output=True, text=True).stderr
    rp = float(re.search(r"max_volume: (-?[\d.]+)", raw).group(1))
    if rp < -30:
        print(name, "skipped: near silent (peak %.1f)" % rp)
        continue
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f, "-af",
                    "silenceremove=start_periods=1:detection=peak:start_threshold=%ddB," % int(rp - 18) + "atrim=0:%s,afade=t=out:st=%s:d=0.08" % (cap, cap - 0.08),
                    "-ar", "44100", "-ac", "1", tmp], check=True)
    o = subprocess.run(["ffmpeg", "-i", tmp, "-af", "volumedetect", "-f", "null", "-"], capture_output=True, text=True).stderr
    peak = float(re.search(r"max_volume: (-?[\d.]+)", o).group(1))
    dur = re.search(r"Duration: (\S+)", o).group(1)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-af", "volume=%.2fdB" % (-1.0 - peak),
                    os.path.join(out_dir, name + ".wav")], check=True)
    print(name, dur, "peak", peak)
os.remove(tmp)
