"""The trailer's sound, mixed outside the game (a muted recording window records no audio): the music LOUD (the Developer
2026-11-07: "the dialogue dips the music out to the point you cant hear it, keep the music loud") with only a light dip
under each line, the voices (assets/cutscenes/trailer/vo2: the radio chain) and the radio deaths (audio/radio) on top.

    python tools/cutscene/mix_trailer.py <video.avi> <out.mp4>
"""
import json
import os
import subprocess
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
SCRIPT = json.load(open(os.path.join(ROOT, "data/cutscenes/trailer/script.json"), encoding="utf8"))
LENGTH = 172.0
MUSIC = os.path.join(ROOT, "assets/cutscenes/music/fighting_for_those_we_love.mp3")


def mix(out_wav):
    ins = ["-i", MUSIC]
    parts, labels = [], []
    for k, ln in enumerate(sorted(SCRIPT["lines"], key=lambda l: l["t"])):
        src = f"assets/cutscenes/trailer/vo2/{ln['id']}.ogg" if "who" in ln else f"audio/radio/{ln['radio']}.wav"
        ins += ["-i", os.path.join(ROOT, src)]
        ms = int((ln["t"] + 0.1) * 1000)
        vol = 1.0 if "who" in ln else 0.8
        parts.append(f"[{k + 1}:a]aresample=48000,aformat=channel_layouts=stereo,adelay={ms}|{ms},volume={vol}[v{k}]")
        labels.append(f"[v{k}]")
    fc = ";".join(parts)
    fc += f";{''.join(labels)}amix=inputs={len(labels)}:normalize=0:duration=longest,apad=whole_dur={LENGTH}[vox]"
    fc += ";[vox]asplit=2[vox1][vsc]"
    fc += f";[0:a]aresample=48000,atrim=0:{LENGTH},afade=t=out:st={LENGTH - 6}:d=6[mus]"
    # (a light dip only: ratio 1.6 from a high threshold, so the music stays up under the lines)
    fc += ";[mus][vsc]sidechaincompress=threshold=0.12:ratio=1.6:attack=60:release=600:makeup=1[duck]"
    fc += ";[duck][vox1]amix=inputs=2:weights='1 1.25':normalize=0:duration=first,alimiter=limit=0.95,loudnorm=I=-13:TP=-1:LRA=12[out]"
    subprocess.run(["ffmpeg", "-y", "-v", "error", *ins, "-filter_complex", fc, "-map", "[out]", "-ar", "48000", out_wav], check=True)


if __name__ == "__main__":
    video, out = sys.argv[1], sys.argv[2]
    wav = os.path.splitext(out)[0] + "_mix.wav"
    mix(wav)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", video, "-i", wav, "-map", "0:v", "-map", "1:a", "-c:v", "libx264", "-preset", "slow",
                    "-crf", "18", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-shortest", "-movflags", "+faststart", out], check=True)
    print("wrote", out)
