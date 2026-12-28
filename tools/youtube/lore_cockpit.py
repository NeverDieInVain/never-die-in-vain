"""The lore cockpit clip as a widescreen video (the Developer 2026-12-14: "video normal format please"): the whole clip, then the
usual black card with the title and the credits. The clip was recorded very quiet (-41 LUFS): a fixed lift and a limiter, no
loudnorm, which would pump the hum up between the bursts.
The Twitter/X copy is the same file. The thumbnail: tools/thumb_lore_cockpit.tscn's render (--name=cockpit --fov=76 --pitch=-25, to
art/), light filters, the title.
    python tools/youtube/lore_cockpit.py [thumb]
"""
import os, shutil, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "hive_beach_f15.py"), encoding="utf-8").read()
exec(src[:src.index("JOBS = {")].replace('"hive_beach_f15")', '"lore_cockpit")').replace("for d in (V_DIR, S_DIR):", "for d in ():"))
CLIP = os.path.join(P, "video-inbox", "lorecockpitimproved.mp4")
L, W, H = 17.85, 1920, 1080
os.makedirs(V_DIR, exist_ok=True)


def thumb():
    r = Image.open(os.path.join(V_DIR, "art", "cockpit.png")).convert("RGB")
    a = np.asarray(r).astype(np.float32) / 255
    a = np.clip(a, 0, 1) ** 0.8 * 1.12  # (the cabin's dark: lifted, to read small)
    glow = np.asarray(Image.fromarray((np.clip(a - 0.6, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(22))).astype(np.float32) / 255
    a = np.clip((a - 0.4) * 1.1 + 0.4, 0, 1) + glow * 0.7
    yy, xx = np.mgrid[0:H, 0:W]
    a *= np.clip(1.08 - 0.3 * (((xx - W / 2) / (W * 0.6)) ** 2 + ((yy - H * 0.45) / (H * 0.65)) ** 2), 0.5, 1.08)[..., None]
    a += np.random.default_rng(7).normal(0, 0.01, (H, W, 1))
    V = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
    V.alpha_composite(grad((W, H), [(980, 150, 200)]))
    serif_line(V, W / 2, 985, 100)
    V.convert("RGB").save(os.path.join(V_DIR, "lore_cockpit_thumbnail.jpg"), quality=94, subsampling=0)


if "thumb" in sys.argv[1:]:
    thumb()
    sys.exit()
out = os.path.join(V_DIR, "lore_cockpit.mp4")
card = Image.new("RGBA", (W, H), (0, 0, 0, 255))
serif_line(card, W / 2, H * 0.43, 110)
for k, ln in enumerate(CREDITS):
    shadowed(card, (W / 2, H * 0.43 + 170 + k * 50), ln, font(30, 550, 85), GREY, blur=5, spread=3)
cp = os.path.join(TMP, "card.png")
card.save(cp)
at, total = L - XF, L - XF + CARD
fc = (f"[0:v]scale={W}:{H}:flags=lanczos,fps=60000/1001,format=yuv420p,settb=AVTB[v];[1:v]fps=60000/1001,format=yuv420p,settb=AVTB[c];"
      f"[v][c]xfade=transition=fade:duration={XF}:offset={at:.3f}[out];"
      f"[0:a]aresample=48000,volume=24dB,afade=t=out:st={at - 0.2:.3f}:d=0.8,apad[g];"
      f"[2:a]aresample=48000,volume=0dB,afade=t=in:d=0.25,afade=t=out:st={CARD - 1.6:.3f}:d=1.6,adelay={int(at * 1000)}:all=1[m];"
      "[g][m]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.8:level=0[a]")
subprocess.run(["ffmpeg", "-y", "-v", "error", "-t", str(L), "-i", CLIP, "-loop", "1", "-t", str(CARD + 1), "-i", cp,
                "-ss", "16.45", "-t", str(CARD), "-i", os.path.join(P, "audio", "music", "neverdieinvain2.mp3"),
                "-filter_complex", fc, "-map", "[out]", "-map", "[a]", "-t", "%.3f" % total, "-c:v", "libx264", "-preset", "slow",
                "-crf", "17", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out], check=True)
print("%.1f s -> %s" % (total, out))
tw = os.path.join(P, "deliverables", "twitter", "lore_cockpit")
os.makedirs(tw, exist_ok=True)
shutil.copyfile(out, os.path.join(tw, "lore_cockpit_twitter.mp4"))
