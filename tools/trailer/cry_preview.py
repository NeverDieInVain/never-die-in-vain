"""Trailer v4 battle cry: hear a take land on the drop. The take placed so its voice ends `lead` s before the drop
(the Developer 2026-10-18: "have it end RIGHT BEFORE the drop"), over "Overpowered" from `from` to `to`, the music
ducked under the voice; written as an mp3.
    python tools/trailer/cry_preview.py <take.wav> <voice_end_s> <out.mp3> [--drop 75.39] [--lead 0.08] [--from 70] [--to 80]
voice_end: cry_gaps.py's voice_end for the take. The take's file starts at drop - lead - voice_end."""
import os
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
args = sys.argv[1:]
opt = lambda k, d: float(args[args.index(k) + 1]) if k in args else d
take, vend, out = args[0], float(args[1]), args[2]
drop, lead, t0, t1 = opt("--drop", 75.39), opt("--lead", 0.08), opt("--from", 70.0), opt("--to", 80.0)
music = next(p for p in (os.path.join(ROOT, "music-inbox", "01 - Overpowered.mp3"),
                         os.path.normpath(os.path.join(ROOT, "..", "..", "..", "music-inbox", "01 - Overpowered.mp3"))) if os.path.exists(p))
at = (opt("--start", drop - lead - vend)) - t0  # (seconds into the preview; --start <track s> places it directly)
# the music dips 6 dB under the cry (from its start to the drop), back up on the drop
dip = "volume='if(between(t,%.3f,%.3f),0.5,1)':eval=frame" % (at, drop - t0)
fc = ("[0:a]aresample=48000,%s[m];[1:a]aresample=48000,aformat=channel_layouts=stereo,adelay=%d|%d,volume=1.4[v];"
      "[m][v]amix=inputs=2:normalize=0,alimiter=limit=0.95,afade=t=in:d=0.3,afade=t=out:st=%.2f:d=0.6[a]") % (
    dip, int(at * 1000), int(at * 1000), t1 - t0 - 0.6)
subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "%.3f" % t0, "-t", "%.3f" % (t1 - t0), "-i", music, "-i", take,
                "-filter_complex", fc, "-map", "[a]", "-c:a", "libmp3lame", "-b:a", "192k", out], check=True)
print("%s: the take at %.2f s of the track (the drop %.2f) -> %s" % (os.path.basename(take), at + t0, drop, out))
