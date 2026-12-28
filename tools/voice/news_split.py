"""Splits a one-take news read (tools/voice/news_take.mjs) into its segments, and gives each a lip track.

  python tools/voice/news_split.py sound-inbox/news/take11 [--out assets/cutscenes/news/vo] [--clean]
(the pieces go through a TV-speaker chain: band-limited, grit, a faint hiss and crackle; --clean leaves them as read)

The cut between segment i and i+1: ElevenLabs' character times bracket it (the end of i's last character, the start
of i+1's first), and it goes in the middle of the quietest 30 ms run inside that bracket. Each piece keeps 0.15 s of
air before its first sound and 0.4 s after its last; one gain for the whole take (the read's own dynamics kept), to
-16 LUFS-ish speech level. Out: <id>.ogg per segment and lips.json: {id: {"secs": length, "lips": [0..9 per 1/15 s]}}
(the mouth's openness from the speech envelope: CutscenePanels' anchor flaps its mouth with it).
"""
import json
import math
import os
import subprocess
import sys
import wave

import numpy as np

FF = os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\Gyan.FFmpeg_Microsoft.Winget.Source_8wekyb3d8bbwe\ffmpeg-9.0.2-full_build\bin\ffmpeg.exe")


def main():
    base = sys.argv[1]
    out = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else "assets/cutscenes/news/vo"
    os.makedirs(out, exist_ok=True)
    meta = json.load(open(base + ".json", encoding="utf-8"))
    w = wave.open(base + ".wav")
    sr = w.getframerate()
    x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32768.0
    al = meta["alignment"]
    st = al["character_start_times_seconds"]
    en = al["character_end_times_seconds"]
    spans = meta["spans"]
    hop = int(sr * 0.01)
    rms = np.array([math.sqrt(float(np.mean(x[i:i + hop] ** 2)) + 1e-12) for i in range(0, len(x), hop)])
    db = 20 * np.log10(rms + 1e-9)
    cuts = [0.0]
    for i in range(len(spans) - 1):
        a = en[spans[i]["end"] - 1]
        b = st[spans[i + 1]["start"]]
        lo, hi = int(min(a, b) * 100) - 30, int(max(a, b) * 100) + 60
        lo, hi = max(lo, 0), min(hi, len(db) - 3)
        best = min(range(lo, hi), key=lambda k: float(np.mean(db[k:k + 3])))
        cuts.append((best + 1.5) / 100.0)
    cuts.append(len(x) / sr)
    peak = float(np.max(np.abs(x)))
    speech = rms[db > 20 * math.log10(peak) - 35]
    gain = 10 ** ((-20.0 - 20 * math.log10(float(np.sqrt(np.mean(speech ** 2))))) / 20.0)
    gain = min(gain, 0.944 / peak)
    lips = {}
    for i, sp in enumerate(spans):
        a, b = int(cuts[i] * sr), int(cuts[i + 1] * sr)
        seg = x[a:b]
        thr = 10 ** ((20 * math.log10(peak) - 45) / 20)
        idx = np.where(np.abs(seg) > thr)[0]
        s0 = max(int(idx[0]) - int(0.15 * sr), 0) if len(idx) else 0
        s1 = min(int(idx[-1]) + int(0.4 * sr), len(seg)) if len(idx) else len(seg)
        seg = seg[s0:s1] * gain
        fade = int(0.04 * sr)
        seg[-fade:] *= np.linspace(1, 0, fade)
        tmp = os.path.join(out, sp["id"] + ".tmp.wav")
        wv = wave.open(tmp, "wb")
        wv.setnchannels(1); wv.setsampwidth(2); wv.setframerate(sr)
        wv.writeframes((np.clip(seg, -1, 1) * 32767).astype(np.int16).tobytes())
        wv.close()
        # The TV's own speaker (the Developer 2026-10-20: "a slight crackle, like it's coming from a TV"): a small CRT
        # speaker's band, a little grit, a faint hiss with sparse crackle under it, a hint of the room. --clean: as read.
        if "--clean" in sys.argv:
            af = []
        else:
            dur = len(seg) / sr
            tv = ("[0:a]highpass=f=230,lowpass=f=5200,equalizer=f=1800:t=q:w=1.2:g=3,equalizer=f=380:t=q:w=1.1:g=2.5,equalizer=f=3000:t=q:w=1.4:g=-3,"
                  "acompressor=threshold=-20dB:ratio=3:attack=4:release=60,asoftclip=type=atan:param=1.4,"
                  "aecho=0.88:0.7:14|29|47|83:0.14|0.10|0.07|0.04[v];"
                  "anoisesrc=d=%.2f:c=pink:a=0.006:r=%d,highpass=f=900,lowpass=f=7000[h];"
                  "aevalsrc='if(lt(random(0)\,0.0009)\,(random(1)-0.5)*0.5\,0)':d=%.2f:s=%d,lowpass=f=3500[c];"
                  "[v][h][c]amix=inputs=3:normalize=0:duration=first") % (dur, sr, dur, sr)
            af = ["-filter_complex", tv]
        subprocess.run([FF, "-y", "-loglevel", "error", "-i", tmp] + af + ["-ar", "44100", "-c:a", "libvorbis", "-q:a", "6", os.path.join(out, sp["id"] + ".ogg")], check=True)
        os.remove(tmp)
        # The lip track: 15 per second, 0 closed .. 9 wide (the envelope over this piece's own speech level).
        step = sr // 15
        env = np.array([float(np.sqrt(np.mean(seg[k:k + step] ** 2))) for k in range(0, len(seg), step)])
        top = float(np.percentile(env, 95)) or 1.0
        lv = [int(min(9, max(0, round((e / top) * 9 - 1.2)))) for e in env]
        lips[sp["id"]] = {"secs": round(len(seg) / sr, 2), "lips": lv}
        print("%-9s %.2f s (cut at %.2f)" % (sp["id"], len(seg) / sr, cuts[i + 1]))
    json.dump(lips, open(os.path.join(out, "lips.json"), "w"), separators=(",", ":"))


if __name__ == "__main__":
    main()
