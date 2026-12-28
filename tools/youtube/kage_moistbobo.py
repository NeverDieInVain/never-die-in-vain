"""The Developer and moistbobo's multiplayer runs of THE LINE, from moistbobo's seat, full length (the Developer 2026-12-16: "do main YT
video for our multiplayer run, me and moistbobo"). The usual black card: the title and the credits.
  run1: moistbobokage1.mp4, the one asked for (2026-12-17: "this one"); cut at 217 s, on SIGNAL LOST.
  run2: kagemoistbobomulti.mp4, made first ("this is the wrong video"); cut at 360.75 s, after the self-destruct, before the pause menu.
    python tools/youtube/kage_moistbobo.py run1|run2 [thumb|twitter]
  twitter: run1's highlights, under X's 2:20 (2026-12-17: "can i have a twitter version too"), through hive_beach_f15.py's build.
"""
import os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
RUN = "run2" if "run2" in sys.argv[1:] else "run1"
NAME, CLIP_F, L = {"run1": ("moistbobo_kage_run1", "moistbobokage1.mp4", 217.0), "run2": ("kage_moistbobo", "kagemoistbobomulti.mp4", 360.75)}[RUN]
RUN_DIR = NAME
src = open(os.path.join(HERE, "hive_beach_f15.py"), encoding="utf-8").read()
exec(src[:src.index("JOBS = {")].replace('"hive_beach_f15")', 'RUN_DIR)').replace("for d in (V_DIR, S_DIR):", "for d in (V_DIR,):"))
CREDITS = CREDITS + ["gameplay recorded by moistbobo"]  # (the Developer 2026-12-16: "Yes, add it")
CLIP = os.path.join(P, "video-inbox", CLIP_F)
W, H = 1920, 1080
out = os.path.join(V_DIR, NAME + "_full.mp4")


def build():
    card = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    serif_line(card, W / 2, H * 0.43, 110)
    for k, ln in enumerate(CREDITS):
        shadowed(card, (W / 2, H * 0.43 + 170 + k * 50), ln, font(30, 550, 85), GREY, blur=5, spread=3)
    cp = os.path.join(TMP, "card.png")
    card.save(cp)
    at, total = L - XF, L - XF + CARD
    fc = (f"[0:v]scale={W}:{H}:flags=lanczos,fps=60,format=yuv420p,settb=AVTB[v];[1:v]fps=60,format=yuv420p,settb=AVTB[c];"
          f"[v][c]xfade=transition=fade:duration={XF}:offset={at:.3f}[out];"
          f"[0:a]aresample=48000,afade=t=in:d=0.3,afade=t=out:st={at - 0.4:.3f}:d=1.0,apad[g];"
          f"[2:a]aresample=48000,volume=0dB,afade=t=in:d=0.25,afade=t=out:st={CARD - 1.6:.3f}:d=1.6,adelay={int(at * 1000)}:all=1[m];"
          "[g][m]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.84:level=0[a]")
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-t", str(L), "-i", CLIP, "-loop", "1", "-t", str(CARD + 1), "-i", cp,
                    "-ss", "16.45", "-t", str(CARD), "-i", os.path.join(P, "audio", "music", "neverdieinvain2.mp3"),
                    "-filter_complex", fc, "-map", "[out]", "-map", "[a]", "-t", "%.3f" % total, "-c:v", "libx264", "-preset", "medium",
                    "-crf", "18", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out], check=True)
    print("%.1f s -> %s" % (total, out))


if not {"thumb", "twitter"} & set(sys.argv[1:]):
    build()


def thumb():
    """The two machines and the BETA (tools/thumb_kage_moistbobo.tscn, to art/) over the clip's own sky and field, light filters."""
    art = os.path.join(V_DIR, "art")
    fr = os.path.join(TMP, "field.png")
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", {"run1": "170", "run2": "356.5"}[RUN], "-i", CLIP, "-frames:v", "1", fr], check=True)
    f = Image.open(fr).convert("RGB")
    hz = 755  # (the renders' horizon)
    sky, ground = {"run1": ((1130, 98, 1830, 318), (1680, 950, 2480, 1230)), "run2": ((1440, 60, 2560, 416), (1440, 416, 2560, 900))}[RUN]  # (clear of the HUD)
    sky, ground = f.crop(sky), f.crop(ground)
    V = Image.new("RGB", (W, H))
    V.paste(sky.resize((W, hz), Image.LANCZOS).filter(ImageFilter.GaussianBlur(2.0)), (0, 0))
    V.paste(ground.resize((W, H - hz), Image.LANCZOS), (0, hz))
    yy, xx = np.mgrid[0:H, 0:W]

    def lay(base, name, haze, gain):
        r = np.asarray(Image.open(os.path.join(art, name)).convert("RGBA")).astype(np.float32) / 255
        al = r[..., 3:]
        c = r[..., :3] * gain * (1 - haze) + np.array([0.47, 0.46, 0.42]) * haze
        return base * (1 - al) + c * al
    a = np.asarray(V).astype(np.float32) / 255 * 1.12
    hz_fade = np.clip(1 - (yy - hz + 30) / 110.0, 0.12, 0.5)[..., None]  # (the far ones deeper in the dust)
    a = lay(a, "horde.png", hz_fade, 0.62)
    dust = np.exp(-((yy - hz - 10) / 45.0) ** 2)[..., None] * 0.28
    a = a * (1 - dust) + np.array([0.5, 0.49, 0.44]) * dust
    pr = Image.open(os.path.join(art, "pair.png")).convert("RGBA").getchannel("A")
    sh = pr.crop((0, 820, W, H)).resize((W, 110)).filter(ImageFilter.GaussianBlur(16))  # (their shadow on the ground)
    m = Image.new("L", (W, H))
    m.paste(sh, (0, 925))
    a *= 1 - np.asarray(m).astype(np.float32)[..., None] / 255 * 0.6
    a = lay(a, "pair.png", 0.04, 0.95)
    a = np.clip((a - 0.4) * 1.1 + 0.4, 0, 1)
    a *= np.clip(1.06 - 0.3 * (((xx - W / 2) / (W * 0.6)) ** 2 + ((yy - H * 0.45) / (H * 0.65)) ** 2), 0.5, 1.06)[..., None]
    a += np.random.default_rng(7).normal(0, 0.01, (H, W, 1))
    V = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
    V.alpha_composite(grad((W, H), [(985, 150, 190)]))
    serif_line(V, W / 2, 990, 100)
    V.convert("RGB").save(os.path.join(V_DIR, NAME + "_thumbnail.jpg"), quality=94, subsampling=0)


if "thumb" in sys.argv[1:]:
    thumb()


if "twitter" in sys.argv[1:]:
    tw = os.path.join(P, "deliverables", "twitter", "moistbobo_kage_run1")
    os.makedirs(tw, exist_ok=True)
    JOBS = {"twitter": ((W, H), [(a, b, None) for a, b in (
        (31.0, 41.0),  # off from the FARP, the red F-15 alongside
        (50.0, 59.0),  # the laser over the fields, the red one overhead
        (66.0, 71.0),  # across the river
        (75.0, 87.0),  # first contact
        (101.0, 108.0),  # the Grapplers
        (125.0, 137.0),  # into the pile of them
        (161.0, 186.0),  # the two side by side, the Destroyers
        (195.0, 217.0),  # the last stand, SIGNAL LOST
    )], os.path.join(tw, "moistbobo_kage_run1_twitter.mp4"))}
    src = open(os.path.join(HERE, "hive_beach_f15.py"), encoding="utf-8").read()  # (its own exec above reused the name)
    exec(src[src.index("def build(key):"):src.index("def thumbs():")].replace('"-crf", "19"', '"-crf", "19", "-maxrate", "14M", "-bufsize", "28M"'))
    build("twitter")
