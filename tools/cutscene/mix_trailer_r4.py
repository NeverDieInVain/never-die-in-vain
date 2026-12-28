"""The BEACHHEAD trailer's soundtrack, mixed offline (a --write-movie run in a muted window records no audio): the music
LOUD (the Developer 2026-11-07: "the dialogue dips the music out to the point you cant hear it, keep the music loud"),
ducked only ~2-3 dB under a line, the lines lifted to sit on top of it; the radio's screams trimmed and faded. Then the
picture and the mix into the .mp4.

Round 4: the second swell (the Developer 2026-11-07: "blend a second swell from 2:10 at around 2:45"): the track's
phrase at 2:49.3 (where it would drop to quiet) cut back to the swell's downbeat at 2:10.41, a 50 ms crossfade.
(mix_trailer.py is the VN cut's.)

    python tools/cutscene/mix_trailer_r4.py <raw.avi> <out.mp4>
"""
import json
import os
import subprocess
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
LENGTH = 210.0
SPLICE, BACK_TO = 169.3, 130.41  # (gen_trailer.py SWELL2; the swell's downbeat in the track)
raw, out = sys.argv[1], sys.argv[2]
d = json.load(open(os.path.join(ROOT, "data/cutscenes/trailer/script.json"), encoding="utf8"))
ins = ["-i", os.path.join(ROOT, "assets/cutscenes/music/fighting_for_those_we_love.mp3")]
parts, labels = [], []
for k, l in enumerate(sorted(d["lines"], key=lambda l: l["t"])):
    if "radio" in l:
        src = os.path.join(ROOT, f"audio/radio/{l['radio']}.wav")
        pre = "atrim=0:3.6,afade=t=out:st=2.8:d=0.8,volume=1.1,"
        at = l["t"]
    else:
        src = os.path.join(ROOT, f"assets/cutscenes/trailer/vo/{l['id']}.ogg")
        pre = "volume=1.9,"
        at = l["t"] + 0.2
    ins += ["-i", src]
    ms = int(at * 1000)
    parts.append(f"[{k + 1}:a]aresample=48000,aformat=channel_layouts=stereo,{pre}adelay={ms}|{ms}[v{k}]")
    labels.append(f"[v{k}]")
fc = ";".join(parts)
fc += f";{''.join(labels)}amix=inputs={len(labels)}:normalize=0:duration=longest,apad=whole_dur={LENGTH}[vox]"
fc += ";[vox]asplit=2[vox1][vsc]"
fc += f";[0:a]aresample=48000,asplit=2[m1][m2]"
fc += f";[m1]atrim=0:{SPLICE + 0.05},asetpts=PTS-STARTPTS[ma]"
fc += f";[m2]atrim={BACK_TO - 0.05}:{BACK_TO + LENGTH - SPLICE + 1},asetpts=PTS-STARTPTS[mb]"
fc += f";[ma][mb]acrossfade=d=0.05:c1=tri:c2=tri,atrim=0:{LENGTH},afade=t=out:st={LENGTH - 6}:d=6[mus]"
# (a gentle duck: ratio 1.6 from a low threshold, about 2-3 dB off the music while someone speaks)
fc += ";[mus][vsc]sidechaincompress=threshold=0.05:ratio=1.6:attack=60:release=400:makeup=1[duck]"
fc += ";[duck][vox1]amix=inputs=2:normalize=0:duration=first,alimiter=limit=0.95[out]"
mix = os.path.splitext(out)[0] + "_mix.wav"
subprocess.run(["ffmpeg", "-y", "-v", "error", *ins, "-filter_complex", fc, "-map", "[out]", "-ar", "48000", mix], check=True)
subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", raw, "-i", mix, "-map", "0:v", "-map", "1:a", "-c:v", "libx264", "-preset", "slow",
                "-crf", "18", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-shortest", "-movflags", "+faststart", out], check=True)
print("wrote", out)
