# NDIV PRE-ALPHA's sound: the game's victory_triumph under the picture and a distant bang for each shell in the cutscene's file
# (a third of a second late, as far off as they burst), out to <name>_music.mp4 beside the recording.
#   python -I tools/dance/ndiv_prealpha_sound.py <cutscene> <recording.mp4>
import json, os, subprocess, sys
HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
name, src = sys.argv[1], sys.argv[2]
cs = json.load(open(os.path.join(HERE, "data", "cutscenes", name + ".json"), encoding="utf8"))
L = float(cs["length"])
bangs = [os.path.join(HERE, "audio", "sfx", f"expl_distant_{i}.mp3") for i in (1, 2, 3)]
cmd = ["ffmpeg", "-y", "-v", "error", "-i", src, "-i", os.path.join(HERE, "audio", "music", "victory_triumph.mp3")]
for b in bangs:
    cmd += ["-i", b]
shells = [s for s in cs["fireworks"] if s["t"] + 0.33 < L]
f, mix = [], []
for i in range(3):
    mine = [s for k, s in enumerate(shells) if k % 3 == i]
    f.append(f"[{i + 2}:a]aresample=48000,aformat=channel_layouts=stereo,atrim=0:2.6,afade=t=out:st=1.2:d=1.4,asplit={len(mine)}" + "".join(f"[b{i}_{k}]" for k in range(len(mine))))
    for k, s in enumerate(mine):
        d = int((s["t"] + 0.33) * 1000)
        pan = max(-0.6, min(0.6, s["at"][0] / 60.0))
        f.append(f"[b{i}_{k}]adelay={d}|{d},volume=0.2,pan=stereo|c0={1 - max(pan, 0):.2f}*c0|c1={1 + min(pan, 0):.2f}*c1[d{i}_{k}]")
        mix.append(f"[d{i}_{k}]")
f.append(f"[1:a]aresample=48000,atrim=0:{L},volume=1.25,afade=t=out:st={L - 1.8}:d=1.8[m]")
f.append("[m]" + "".join(mix) + f"amix=inputs={len(mix) + 1}:normalize=0:duration=first,alimiter=limit=0.89[a]")
out = src.rsplit(".", 1)[0] + "_music.mp4"
subprocess.run(cmd + ["-filter_complex", ";".join(f), "-map", "0:v", "-map", "[a]", "-c:v", "copy", "-c:a", "aac", "-b:a", "192k", "-t", str(L), "-movflags", "+faststart", out], check=True)
print("wrote", out)
