"""Trailer edit: cut Movie Maker captures into a beat-cut trailer with ffmpeg.

    python tools/trailer/edit.py <captures_dir> <work_dir> <out_master.mp4> [--share <out_share.mp4>]

The cut list (CUTS) is below: game shots (capture, in, length, speed, game-audio gain, flash),
text cards and black. MUSIC lists the pieces of the track laid end to end under the cut (the
game audio stays on top: the music is side-chain ducked under it). Everything renders at
1920x1080 / 60 fps; H.264 + AAC.
v3 additions: "mix": "front" (the music up front, the game under it at game_gain, the music dipped only in
the "duck" windows [start, end, dB]); a "titleseq" piece (words on black, then the title art slamming in
on given hits: render_titleseq); every piece snapped to whole frames on the cut list's running time.
"""
import json
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MUSIC = os.path.join(ROOT, "audio", "music", "neverdieinvain2.mp3")
TITLE_ART = os.path.join(ROOT, "assets", "ui", "title_bg.png")
W, H, FPS = 1920, 1080, 60
FONT_BIG = r"C:\Windows\Fonts\georgiab.ttf"
FONT_SMALL = r"C:\Windows\Fonts\bahnschrift.ttf"

BEAT = 60.0 / 144.0  # the track's tempo (neverdieinvain2: ~144 BPM)

# ("shot", capture, in_s, len_s, {opts})   opts: speed (0.5 = half speed), gain (game audio dB),
#                                                 flash (white flash at the head), zoom (crop-in), fadeout
# ("card", text, len_s, {opts})            opts: sub (small line), size
# ("black", len_s)
CUTS = []
# (start_s, len_s) pieces of the music track, laid end to end; None: silence of len_s
MUSIC_PIECES = []
# v5: the cut list's "grade" (an ffmpeg filter chain) on every game shot that doesn't set its own
# ("grade": "" on a shot: none); "vignette": true adds a soft vignette to them.
GRADE = {"all": "", "vignette": False}


def tparse(v, plan):
    """v4 times: a number (s), "@<s>" (s on the edit's clock) or "@b<bar>" (plan["grid"]: {"b0", "bar"}: the
    music's bar lines, fractional bars for beats: @b26.25 is bar 26's second beat)."""
    if not isinstance(v, str):
        return float(v)
    v = v.lstrip("@")
    if v.startswith("b"):
        g = plan["grid"]
        return g["b0"] + float(v[1:]) * g["bar"]
    return float(v)


def cap_path(cap_dir, name):
    """v8: <captures_dir> may list several folders joined with ";" (v8's new captures beside v6's): the first that has it."""
    dirs = cap_dir.split(";")
    for d in dirs:
        q = os.path.join(d, name + ".avi")
        if os.path.exists(q):
            return q
    return os.path.join(dirs[0], name + ".avi")


def _tl(L):
    """Output length: exactly round(L x FPS) frames, the sound cut to the same length."""
    return ["-t", "%.5f" % L, "-frames:v", str(int(round(L * FPS)))]


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        print(" ".join(cmd))
        print(r.stderr[-3000:])
        raise SystemExit(1)


def card_png(path, text, sub="", size=96, art=None):
    img = Image.new("RGB", (W, H), (0, 0, 0)) if art is None else Image.open(art).convert("RGB").resize((W, H), Image.LANCZOS)
    d = ImageDraw.Draw(img)
    f = ImageFont.truetype(FONT_BIG, size)
    spaced = " ".join(text) if len(text) < 30 else text  # (letter-spaced, like the title art)
    tw = d.textlength(spaced, font=f)
    d.text(((W - tw) / 2, H / 2 - size * 0.7), spaced, font=f, fill=(235, 232, 228))
    if sub:
        fs = ImageFont.truetype(FONT_SMALL, 30)
        sw = d.textlength(sub, font=fs)
        d.text(((W - sw) / 2, H / 2 + size * 0.6), sub, font=fs, fill=(170, 160, 150))
    img.save(path)


LEGAL_LINE = "Unofficial free fan game - not affiliated with the Muv-Luv rights holders - never send money"


def _word_img(text, size, colour):
    f = ImageFont.truetype(FONT_BIG, size)
    spaced = " ".join(text)
    d = ImageDraw.Draw(Image.new("RGB", (8, 8)))
    tw = int(d.textlength(spaced, font=f))
    img = Image.new("RGBA", (tw + 40, int(size * 1.5)), (0, 0, 0, 0))
    ImageDraw.Draw(img).text((20, int(size * 0.15)), spaced, font=f, fill=colour)
    return img


def render_titleseq(out, L, o, work):
    """v3's ending: the music flares back in out of the silence and the title comes in on its hits.
    o["events"]: [t, "word", text(, "red")] a word alone on black, punched in; [t, "slam"] the title
    art slams in (white flash, scale punch, then a slow push); [t, "punch"] another hit on the art (a
    smaller punch and flash). o["legal_at"]: the fan-game line fades in then. o["fadeout"]: s at the end."""
    import numpy as np
    # (v13: "art_scale" 1.0 shows the whole poster at rest (the new title art: the cast group at the bottom edge, the
    # title painted in at the top); v3-v12's 1.2 framed its middle 83 %)
    sc = float(o.get("art_scale", 1.2))
    art = Image.open(o.get("art", TITLE_ART)).convert("RGB").resize((int(W * 1.2), int(H * 1.2)), Image.LANCZOS)
    ev = sorted(o["events"], key=lambda e: e[0])
    words = {}
    for e in ev:
        if e[1] == "word":
            red = len(e) > 3 and e[3] == "red"
            words[e[0]] = _word_img(e[2], 150, (200, 24, 30) if red else (236, 232, 226))
    slam = next((e[0] for e in ev if e[1] == "slam"), L)
    punches = [e[0] for e in ev if e[1] in ("slam", "punch")]
    fs = ImageFont.truetype(FONT_SMALL, 26)
    legal = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    dl = ImageDraw.Draw(legal)
    lw = dl.textlength(LEGAL_LINE, font=fs)
    lines = o.get("legal", [LEGAL_LINE])  # (v5: several lines, the menu's own wording; the first the brightest)
    lw = max(dl.textlength(t, font=fs) for t in lines)
    y0 = H - 40 - 38 * len(lines)
    dl.rectangle(((W - lw) / 2 - 24, y0 - 12, (W + lw) / 2 + 24, H - 32), fill=(0, 0, 0, 165))  # (readable over the art)
    for j, t in enumerate(lines):
        dl.text(((W - dl.textlength(t, font=fs)) / 2, y0 + 38 * j), t, font=fs,
                fill=(235, 225, 215, 240) if j == 0 else (190, 182, 175, 225))
    legal_at = o.get("legal_at", L)
    fade = o.get("fadeout", 1.5)
    p = subprocess.Popen(["ffmpeg", "-y", "-v", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "%dx%d" % (W, H), "-r", str(FPS),
                          "-i", "-", "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo"] + _tl(L) + [
                          "-c:v", "libx264", "-preset", "medium", "-crf", "16", "-pix_fmt", "yuv420p", "-r", str(FPS),
                          "-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2", out], stdin=subprocess.PIPE)
    n = int(round(L * FPS))
    for k in range(n):
        t = k / FPS
        if t < slam:
            frame = Image.new("RGB", (W, H), (0, 0, 0))
            wt = [x for x in words if x <= t]
            if wt:
                t0 = max(wt)
                wi = words[t0]
                s = 1.0 + 0.18 * np.exp(-(t - t0) / 0.06)
                im = wi.resize((int(wi.width * s), int(wi.height * s)), Image.BILINEAR)
                frame.paste(im, ((W - im.width) // 2, (H - im.height) // 2), im)
                fl = 0.55 * np.exp(-(t - t0) / 0.05)
                if fl > 0.01:
                    frame = Image.blend(frame, Image.new("RGB", (W, H), (255, 255, 255)), float(fl) * 0.35)
        else:
            z = 1.0 + 0.04 * (t - slam) / max(L - slam, 0.1)
            fl = 0.0
            for tp in punches:
                if t >= tp:
                    big = tp == slam
                    z += (0.12 if big else 0.045) * np.exp(-(t - tp) / (0.09 if big else 0.07))
                    fl = max(fl, (0.9 if big else 0.45) * np.exp(-(t - tp) / (0.08 if big else 0.05)))
            cw, ch = int(art.width / (sc * z)), int(art.height / (sc * z))
            cx, cy = art.width // 2, art.height // 2
            frame = art.crop((cx - cw // 2, cy - ch // 2, cx - cw // 2 + cw, cy - ch // 2 + ch)).resize((W, H), Image.BILINEAR)
            if o.get("art_dy"):
                # (v14: the art raised art_dy px over a black strip, so the fan-game lines sit under the cast group,
                # not over its lowest face)
                up = Image.new("RGB", (W, H), (0, 0, 0))
                up.paste(frame, (0, -int(o["art_dy"])))
                frame = up
            if fl > 0.01:
                frame = Image.blend(frame, Image.new("RGB", (W, H), (255, 255, 255)), float(min(fl, 1.0)))
            if t >= legal_at:
                a = min(1.0, (t - legal_at) / 0.5)
                lg = legal.copy()
                lg.putalpha(lg.getchannel("A").point(lambda v: int(v * a)))
                frame.paste(lg, (0, 0), lg)
        if t > L - fade:
            frame = Image.blend(Image.new("RGB", (W, H), (0, 0, 0)), frame, float(max(0.0, (L - t) / fade)))
        p.stdin.write(frame.tobytes())
    p.stdin.close()
    if p.wait() != 0:
        raise SystemExit("titleseq failed")


def render_portraits(out, L, o, cap_dir, work):
    """v6: the pilots on the comms screen, one face per slot (o["faces"]: [[portrait, talk portrait or "", NAME, mood],
    ...], each L / n long; portraits under assets/portraits/), over a darkened, blurred cockpit frame (o["bg"]: [capture,
    time]). Moods: "yell" (the mouth frames flapping, the frame shaking, the alarm red), "grim" (a slow push, steady),
    "fear" (a tremor, cold). Each face punches in on its cut with a white tick; the screen has scanlines and a soft
    RGB split, so the 256 px art holds up blown up."""
    import numpy as np
    from PIL import ImageFilter
    faces = o["faces"]
    n = int(round(L * FPS))
    per = n / float(len(faces))
    bg = None
    if o.get("bg"):
        r = subprocess.run(["ffmpeg", "-v", "error", "-ss", "%.3f" % o["bg"][1], "-i", cap_path(cap_dir, o["bg"][0]),
                            "-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "%dx%d" % (W, H), "-"], capture_output=True)
        if len(r.stdout) == W * H * 3:
            bg = Image.frombytes("RGB", (W, H), r.stdout).filter(ImageFilter.GaussianBlur(9))
    if bg is None:
        bg = Image.new("RGB", (W, H), (10, 12, 16))
    bg = Image.eval(bg, lambda v: int(v * 0.45))
    S = 780  # the screen's picture, px
    scan = Image.new("L", (S, S), 0)
    ds = ImageDraw.Draw(scan)
    for y in range(0, S, 4):
        ds.line([(0, y), (S, y)], fill=60)
    fn = ImageFont.truetype(FONT_SMALL, 34)
    fs = ImageFont.truetype(FONT_SMALL, 22)
    cache = {}

    def face(path):
        if path not in cache:
            im = Image.open(os.path.join(ROOT, "assets", "portraits", path + ".png")).convert("RGB").resize((S, S), Image.LANCZOS)
            im = im.filter(ImageFilter.UnsharpMask(3, 80, 2))
            r_, g_, b_ = im.split()
            im = Image.merge("RGB", (r_.transform(im.size, Image.AFFINE, (1, 0, -3, 0, 1, 0)), g_, b_.transform(im.size, Image.AFFINE, (1, 0, 3, 0, 1, 0))))
            im = Image.composite(Image.new("RGB", (S, S), (0, 0, 0)), im, scan)
            cache[path] = im
        return cache[path]
    p = subprocess.Popen(["ffmpeg", "-y", "-v", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "%dx%d" % (W, H), "-r", str(FPS),
                          "-i", "-", "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo"] + _tl(L) + [
                          "-c:v", "libx264", "-preset", "medium", "-crf", "16", "-pix_fmt", "yuv420p", "-r", str(FPS),
                          "-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2", out], stdin=subprocess.PIPE)
    rng = np.random.default_rng(7)
    for k in range(n):
        j = min(int(k / per), len(faces) - 1)
        lt = (k - j * per) / FPS  # s into this face
        f = faces[j]
        mood = f[3] if len(f) > 3 else "grim"
        talk = f[1] and mood == "yell" and int(lt / 0.075) % 2 == 1
        im = face(f[1] if talk else f[0])
        z = 1.0 + 0.10 * np.exp(-lt / 0.07) + (0.035 * lt if mood != "yell" else 0.0)
        sz = int(S * z)
        pic = im.resize((sz, sz), Image.BILINEAR).crop(((sz - S) // 2, (sz - S) // 2, (sz - S) // 2 + S, (sz - S) // 2 + S))
        sh = {"yell": 9.0, "fear": 3.0}.get(mood, 0.0)
        dx, dy = (rng.normal(0, sh, 2) if sh else (0, 0))
        frame = bg.copy()
        if mood == "yell":  # the alarm's red wash over the cockpit
            a = 0.35 + 0.25 * np.sin(lt * 26)
            frame = Image.blend(frame, Image.new("RGB", (W, H), (120, 8, 6)), float(max(0.0, a)))
        elif mood == "fear":
            frame = Image.blend(frame, Image.new("RGB", (W, H), (8, 20, 40)), 0.3)
        x0, y0 = int((W - S) / 2 + dx), int((H - S) / 2 - 75 + dy)  # (up: the subtitles sit under the name strip)
        d = ImageDraw.Draw(frame)
        d.rectangle((x0 - 14, y0 - 14, x0 + S + 14, y0 + S + 64), fill=(18, 20, 24), outline=(90, 96, 104), width=3)
        frame.paste(pic, (x0, y0))
        d.text((x0 + 4, y0 + S + 14), f[2], font=fn, fill=(232, 206, 120))
        live = "TRANSMITTING" if mood == "yell" else "DATALINK"
        d.text((x0 + S - d.textlength(live, font=fs) - 4, y0 + S + 22), live, font=fs, fill=(200, 60, 50) if mood == "yell" else (120, 170, 150))
        fl = 0.6 * np.exp(-lt / 0.045)
        if fl > 0.02:
            frame = Image.blend(frame, Image.new("RGB", (W, H), (255, 255, 255)), float(fl))
        p.stdin.write(frame.tobytes())
    p.stdin.close()
    if p.wait() != 0:
        raise SystemExit("portraits failed")


SR = 48000


def _decode(path, ss=None, t=None):
    """Any sound (or a video's sound) as float32 stereo at 48 kHz."""
    import numpy as np
    cmd = ["ffmpeg", "-v", "error"]
    if ss is not None:
        cmd += ["-ss", "%.4f" % ss]
    if t is not None:
        cmd += ["-t", "%.5f" % t]
    cmd += ["-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"]
    r = subprocess.run(cmd, capture_output=True)
    if r.returncode != 0:
        raise SystemExit("decode failed: %s\n%s" % (path, r.stderr[-800:]))
    return np.frombuffer(r.stdout, np.float32).reshape(-1, 2).copy()


def _windows(n, windows, plan):
    """A gain curve from [start, end, dB] windows (edit times; ramps 0.12 s in, 0.3 s out)."""
    import numpy as np
    t = np.arange(n) / SR
    db = np.zeros(n, np.float32)
    for w in windows:
        s, e, d = tparse(w[0], plan), tparse(w[1], plan), float(w[2])
        db += d * np.clip((t - s) / 0.12, 0, 1) * np.clip((e - t) / 0.3, 0, 1)
    return np.power(10.0, db / 20.0).astype(np.float32)


def _follow(x, att=0.02, rel=0.35):
    """A voice bus's level (10 ms RMS blocks, attack / release smoothed), per sample."""
    import numpy as np
    a = np.abs(x).max(1)
    blk = SR // 100
    nb = len(a) // blk + 1
    r = np.sqrt((np.pad(a, (0, nb * blk - len(a))).reshape(nb, blk) ** 2).mean(1))
    out = np.zeros(nb, np.float32)
    ka, kr = np.exp(-0.01 / att), np.exp(-0.01 / rel)
    v = 0.0
    for i in range(nb):
        k = ka if r[i] > v else kr
        v = k * v + (1 - k) * r[i]
        out[i] = v
    return np.repeat(out, blk)[:len(a)]


def _biquad(e):
    """One RBJ-cookbook biquad as a scipy sos row (see mix_v4's fg_eq)."""
    import numpy as np
    k, f0 = e[0], float(e[1])
    w = 2 * np.pi * f0 / SR
    cw, sw = np.cos(w), np.sin(w)
    if k == "hp":
        al = sw / (2 * (e[2] if len(e) > 2 else 0.707))
        b = [(1 + cw) / 2, -(1 + cw), (1 + cw) / 2]
        a = [1 + al, -2 * cw, 1 - al]
    elif k == "peak":
        A = 10 ** (e[2] / 40.0)
        al = sw / (2 * (e[3] if len(e) > 3 else 1.0))
        b = [1 + al * A, -2 * cw, 1 - al * A]
        a = [1 + al / A, -2 * cw, 1 - al / A]
    elif k == "hshelf":
        A = 10 ** (e[2] / 40.0)
        al = sw / 2 * np.sqrt(2)
        sa = 2 * np.sqrt(A) * al
        b = [A * ((A + 1) + (A - 1) * cw + sa), -2 * A * ((A - 1) + (A + 1) * cw), A * ((A + 1) + (A - 1) * cw - sa)]
        a = [(A + 1) - (A - 1) * cw + sa, 2 * ((A - 1) - (A + 1) * cw), (A + 1) - (A - 1) * cw - sa]
    else:
        raise SystemExit("fg_eq: unknown filter %s" % k)
    return np.array([[b[0] / a[0], b[1] / a[0], b[2] / a[0], 1.0, a[1] / a[0], a[2] / a[0]]])


def _silences(plan):
    """v7: the plan's "silence" windows ([start, end], edit times): forced to digital zero in the mix and again
    after the master's gain and limiter (so no loudness lift or noise floor can reach them)."""
    return [(tparse(s[0], plan), tparse(s[1], plan)) for s in plan.get("silence", [])]


def _loudness(path):
    """Integrated loudness (LUFS) and true peak (dBTP) of a file, from ffmpeg's ebur128 meter."""
    import re
    r = subprocess.run(["ffmpeg", "-v", "info", "-nostats", "-i", path, "-vn", "-af", "ebur128=peak=true", "-f", "null", "-"],
                       capture_output=True, text=True)
    s = r.stderr[r.stderr.rfind("Summary:"):]
    i = float(re.search(r"I:\s+(-?[\d.]+) LUFS", s).group(1))
    tp = float(re.search(r"Peak:\s+(-?[\d.inf]+) dBFS", s).group(1))
    return i, tp


def mix_v4(plan, body, total, work):
    """v4's sound, mixed here rather than in one ffmpeg graph (dozens of radio clips): the game's own sound
    (each shot's gain already in it) at game_gain; the music pieces end to end ("src": a key of music_src);
    the radio in two buses: "fg" lines (the story's own lines, the battle cry) on top, the background chatter
    ("fg": false, low, panned, overlapping) under; the music dips under the fg bus (fg_duck dB at full voice)
    and in the plan's "duck" windows; the background chatter dips under the fg bus too (bg_duck dB)."""
    import numpy as np
    from scipy.io import wavfile
    n = int(round(total * SR))
    fit = lambda x: np.pad(x, ((0, max(0, n - len(x))), (0, 0)))[:n]
    game = fit(_decode(body)) * 10 ** (plan.get("game_gain", 0.0) / 20)
    srcs = plan.get("music_src", {})
    pieces = []
    for mp in plan["music"]:
        L = mp["len"]
        if mp.get("from") is None:
            pieces.append(np.zeros((int(round(L * SR)), 2), np.float32))
            continue
        cands = srcs.get(mp.get("src", ""), mp.get("src", MUSIC))
        # (a list: the first that exists; the Developer's track stays in music-inbox/, untracked, so a helper
        # worktree reads the main checkout's copy three levels up)
        cands = cands if isinstance(cands, list) else [cands]
        p = next((q if os.path.isabs(q) else os.path.normpath(os.path.join(ROOT, q)) for q in cands
                  if os.path.exists(q if os.path.isabs(q) else os.path.join(ROOT, q))), None)
        if p is None:
            raise SystemExit("music not found: %s" % cands)
        x = _decode(p, mp["from"], L)
        x = np.pad(x, ((0, max(0, int(round(L * SR)) - len(x))), (0, 0)))[:int(round(L * SR))]
        m = len(x)
        g = np.ones(m, np.float32)
        fi, fo = mp.get("fadein", 0.0), mp.get("fadeout", 0.03)
        if fi:
            g *= np.clip(np.arange(m) / (fi * SR), 0, 1)
        if fo and mp.get("floor") is not None:
            # v12 (the Developer: "fading out the overpowered soundtrack less"): the fade starts at "fadeat" s into the
            # piece and goes down to "floor" dB over fadeout (dB-linear, shaped by fadecurve), then holds there to the
            # piece's end (a 30 ms seam fade)
            k = np.clip((np.arange(m) - mp.get("fadeat", L - fo) * SR) / (fo * SR), 0, 1) ** (mp.get("fadecurve", 1.0))
            g *= np.power(10.0, float(mp["floor"]) * k / 20.0).astype(np.float32)
            g *= np.clip((m - np.arange(m)) / (0.03 * SR), 0, 1)
        elif fo:
            g *= np.clip((m - np.arange(m)) / (fo * SR), 0, 1) ** (mp.get("fadecurve", 1.0))
        pieces.append(x * g[:, None] * 10 ** ((mp.get("gain", 0.0) + plan.get("music_gain", 0.0)) / 20))
    music = fit(np.concatenate(pieces))
    fg = np.zeros((n, 2), np.float32)
    bg = np.zeros((n, 2), np.float32)
    sfx = np.zeros((n, 2), np.float32)  # (v5: "bus": "sfx" entries: the game's own sounds laid on the cut, no ducking)
    for r in plan.get("radio", []) + plan.get("sfx", []):
        p = r["file"] if os.path.isabs(r["file"]) else os.path.join(ROOT, r["file"])
        x = _decode(p, r.get("from"), r.get("len"))
        at_shift = 0.0
        if r.get("bus") != "sfx" and plan.get("declick", True) and not r.get("raw"):
            # v6 (the Developer: a harsh "CHHHK" at 0:29 and 0:48): the radio chain's squelch, ~70 ms of click
            # at the head and a ~50 ms noise burst in the last 50 ms of every take: cut both, soft edges
            # (25 ms in, 80 ms out); the line keeps its place (the head cut moves the start on).
            h, tl = int(0.075 * SR), int(0.06 * SR) if r.get("len") is None else 0
            if r.get("len") is None and len(x) > SR // 2:
                # (and found, not guessed: the first 5 ms block of the last 300 ms whose hiss, x[n] - x[n-1], is 6 dB
                # over the take's 95th percentile: the tail cut 10 ms before it, if that's earlier than the fixed 60 ms)
                hf = np.abs(np.diff(x.mean(1)))
                blk = SR // 200
                nb = len(hf) // blk
                e = 20 * np.log10(np.sqrt((hf[:nb * blk].reshape(nb, blk) ** 2).mean(1)) + 1e-7)
                ref = np.percentile(e[: max(1, nb - 60)], 95)  # (the take's loudest sibilants: speech never trips it)
                tail = np.where(e[nb - 60:] > ref + 6.0)[0]
                if tail.size:
                    tl = max(tl, len(x) - ((nb - 60 + int(tail[0])) * blk - SR // 100))
            x = x[h:len(x) - tl] if len(x) > h + tl + SR // 10 else x
            at_shift = 0.075
            fi, fo = int(0.025 * SR), int(0.08 * SR)
            x[:fi] *= np.linspace(0, 1, fi)[:, None]
            x[-fo:] *= np.linspace(1, 0, fo)[:, None]
        x *= 10 ** (r.get("gain", 0.0) / 20)
        pan = float(r.get("pan", 0.0))
        x[:, 0] *= min(1.0, 1.0 - pan)
        x[:, 1] *= min(1.0, 1.0 + pan)
        if r.get("fadeout"):
            k = int(r["fadeout"] * SR)
            x[-k:] *= np.linspace(1, 0, min(k, len(x)))[:, None]
        a = int(round((tparse(r["at"], plan) + at_shift) * SR))
        bus = sfx if r.get("bus") == "sfx" else (fg if r.get("fg") else bg)
        if a >= n:
            continue
        seg = x[:n - a]
        bus[a:a + len(seg)] += seg
    if plan.get("fg_eq"):
        # v7 (the Developer: no music ducking, the lines cut through on their own): the fg bus EQ'd for presence,
        # RBJ biquads: ["hp", Hz, Q] / ["peak", Hz, dB, Q] / ["hshelf", Hz, dB]
        from scipy.signal import sosfilt
        for e in plan["fg_eq"]:
            fg = sosfilt(_biquad(e), fg, axis=0).astype(np.float32)
    lvl = np.clip(_follow(fg) / plan.get("fg_ref", 0.08), 0, 1)
    duck_m = np.power(10.0, plan.get("fg_duck", -7.0) * lvl / 20.0) * _windows(n, plan.get("duck", []), plan)
    duck_b = np.power(10.0, plan.get("bg_duck", -8.0) * lvl / 20.0) * _windows(n, plan.get("bg_windows", []), plan)
    mix = game + music * duck_m[:, None] + bg * (10 ** (plan.get("bg_gain", 0.0) / 20)) * duck_b[:, None] \
        + fg * 10 ** (plan.get("fg_gain", 0.0) / 20) + sfx
    # v8 (the Developer: "radio barks more prominent over the soundtrack rather than vice versa"): a report of every
    # radio line's level against the music's under it (RMS over the line, dB): the music has to stay on top.
    mus_b = music * duck_m[:, None]
    fg_b = fg * 10 ** (plan.get("fg_gain", 0.0) / 20)
    bg_b = bg * (10 ** (plan.get("bg_gain", 0.0) / 20)) * duck_b[:, None]
    rms = lambda x: 20 * np.log10(np.sqrt((x ** 2).mean()) + 1e-9)
    from scipy.signal import butter, sosfilt as _sf
    band = butter(4, [1000, 4000], "bandpass", fs=SR, output="sos")  # (the speech band: is it still heard)
    for r in plan.get("radio", []):
        a = int(round(tparse(r["at"], plan) * SR))
        bus = fg_b if r.get("fg") else bg_b
        seg = bus[a:a + 6 * SR]
        act = np.abs(seg).max(1) > 10 ** (-50 / 20)
        if act.sum() < SR // 10:
            continue
        b = a + int(np.where(act)[0][-1])
        v, mu = rms(bus[a:b]), rms(mus_b[a:b])
        vb, mb = rms(_sf(band, bus[a:b], axis=0)), rms(_sf(band, mus_b[a:b], axis=0))
        print("RADIO %6.2f %-3s %-36s voice %6.1f dB  music %6.1f dB  (voice - music %+5.1f; 1-4 kHz %+5.1f)" % (
            tparse(r["at"], plan), "fg" if r.get("fg") else "bg", os.path.basename(r["file"]), v, mu, v - mu, vb - mb))
    pk = np.abs(mix).max()
    if pk > 0.98:  # (soft: only the loudest peaks get squashed; alimiter in the encode does the rest)
        mix = np.tanh(mix / 0.98 * 1.2) / np.tanh(1.2) * 0.98
    for a, b in _silences(plan):  # v7: true digital silence (the hard cut to black: everything, every bus)
        mix[int(round(a * SR)):int(round(b * SR))] = 0.0
    out = os.path.join(work, "mix_v4.wav")
    wavfile.write(out, SR, mix.astype(np.float32))
    return out


def render_subs(plan, work):
    """v4 subtitles: [at, dur, text, {size, y: "bottom" | "center", colour}] -> full-frame PNG overlays."""
    res = []
    for j, s in enumerate(plan.get("subs", [])):
        a = tparse(s[0], plan)
        b = a + float(s[1])
        o = s[3] if len(s) > 3 else {}
        img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        f = ImageFont.truetype(o.get("font", FONT_SMALL), o.get("size", 40))
        tw = d.textlength(s[2], font=f)
        y = H / 2 - o.get("size", 40) * 0.6 if o.get("y") == "center" else H - 130
        d.text(((W - tw) / 2, y), s[2], font=f, fill=tuple(o.get("colour", (245, 240, 230))), stroke_width=3, stroke_fill=(0, 0, 0))
        png = os.path.join(work, "sub%02d.png" % j)
        img.save(png)
        res.append((png, a, b))
    return res


def render_piece(i, c, cap_dir, work):
    out = os.path.join(work, "p%02d.mp4" % i)
    venc = ["-c:v", "libx264", "-preset", "medium", "-crf", "16", "-pix_fmt", "yuv420p", "-r", str(FPS)]
    aenc = ["-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2"]
    out = out.replace(".mp4", ".mov")
    if c[0] == "black":
        run(["ffmpeg", "-y", "-v", "error", "-f", "lavfi", "-i", "color=black:s=%dx%d:r=%d" % (W, H, FPS),
             "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo", ] + _tl(c[1]) + venc + aenc + [out])
        return out, c[1]
    if c[0] == "card":
        o = c[3] if len(c) > 3 else {}
        png = os.path.join(work, "card%02d.png" % i)
        card_png(png, c[1], o.get("sub", ""), o.get("size", 96))
        L = c[2]
        fin, fout = o.get("fadein", 0.15), o.get("fadeout", 0.15)
        vf = "fade=t=in:st=0:d=%.2f,fade=t=out:st=%.3f:d=%.2f" % (fin, L - fout, fout)
        if o.get("push"):
            vf = "scale=%d:%d,zoompan=z='1+0.06*on/(%d)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=1:s=%dx%d:fps=%d," % (W * 2, H * 2, int(L * FPS), W, H, FPS) + vf
        run(["ffmpeg", "-y", "-v", "error", "-loop", "1", "-framerate", str(FPS), "-i", png,
             "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo", ] + _tl(L) + ["-vf", vf] + venc + aenc + [out])
        return out, L
    if c[0] == "portraits":
        render_portraits(out, c[1], c[2], cap_dir, work)
        return out, c[1]
    if c[0] == "titleseq":
        if "art" in c[2]:
            c[2]["art"] = c[2]["art"].replace("{caps}", cap_dir)
        render_titleseq(out, c[1], c[2], work)
        return out, c[1]
    if c[0] == "ph":
        # v4: a placeholder slate for a shot still being built (the carrier scene): dark, striped, labelled,
        # so the cut's timing is final and the real footage drops into the same slot.
        L = c[2]
        o = c[3] if len(c) > 3 else {}
        png = os.path.join(work, "ph%02d.png" % i)
        img = Image.new("RGB", (W, H), (14, 18, 26))
        d = ImageDraw.Draw(img)
        for x in range(-H, W, 60):
            d.line([(x, H), (x + H, 0)], fill=(20, 26, 36), width=18)
        f = ImageFont.truetype(FONT_SMALL, 34)
        fb = ImageFont.truetype(FONT_BIG, 64)
        t1 = "PLACEHOLDER"
        d.text(((W - d.textlength(t1, font=f)) / 2, H / 2 - 110), t1, font=f, fill=(230, 160, 40))
        d.text(((W - d.textlength(c[1], font=fb)) / 2, H / 2 - 50), c[1], font=fb, fill=(235, 232, 228))
        if o.get("sub"):
            d.text(((W - d.textlength(o["sub"], font=f)) / 2, H / 2 + 50), o["sub"], font=f, fill=(150, 160, 175))
        img.save(png)
        run(["ffmpeg", "-y", "-v", "error", "-loop", "1", "-framerate", str(FPS), "-i", png,
             "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo", ] + _tl(L) + venc + aenc + [out])
        return out, L
    if c[0] == "title":
        L = c[1]
        # The key art slams in on the hit: a white flash, a scale punch settling into a slow push.
        n = int(L * FPS)
        z = "if(lt(on,12),1.12-0.10*on/12,1.02+0.05*(on-12)/%d)" % max(1, n - 12)
        png = os.path.join(work, "title_line.png")
        img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        fs = ImageFont.truetype(FONT_SMALL, 26)
        line = "Unofficial free fan game"
        d.text(((W - d.textlength(line, font=fs)) / 2, H - 70), line, font=fs, fill=(225, 215, 205, 230))
        img.save(png)
        vf = ("[0:v]scale=%d:%d,zoompan=z='%s':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=1:s=%dx%d:fps=%d,"
              "eq=brightness='if(lt(t,0.25),0.9*(1-t/0.25),0)':eval=frame[a];[a][1:v]overlay=0:0:enable='gte(t,1.2)',"
              "fade=t=out:st=%.3f:d=1.2[v]") % (W * 2, H * 2, z, W, H, FPS, L - 1.2)
        run(["ffmpeg", "-y", "-v", "error", "-loop", "1", "-framerate", str(FPS), "-i", TITLE_ART,
             "-loop", "1", "-framerate", str(FPS), "-i", png,
             "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo"] + _tl(L) + [
             "-filter_complex", vf, "-map", "[v]", "-map", "2:a"] + venc + aenc + [out])
        return out, L
    # a game shot
    _, cap, t0, L, o = c
    src = cap_path(cap_dir, cap)
    sp = o.get("speed", 1.0)
    src_len = L * sp
    vf = []
    if o.get("zoom"):
        z = o["zoom"]
        vf.append("crop=iw/%.3f:ih/%.3f:(iw-iw/%.3f)*%.3f:(ih-ih/%.3f)*%.3f" % (z, z, z, o.get("zx", 0.5), z, o.get("zy", 0.5)))
    vf.append("scale=%d:%d:flags=lanczos" % (W, H))
    if sp != 1.0:
        vf.append("setpts=PTS/%.4f" % sp)
        if sp < 1.0:
            vf.append("minterpolate=fps=%d:mi_mode=blend" % FPS)
    if o.get("flash"):
        vf.append("eq=brightness='if(lt(t,0.12),0.7*(1-t/0.12),0)':eval=frame")
    if o.get("fadein"):
        vf.append("fade=t=in:st=0:d=%.2f" % o["fadein"])
    if o.get("fadeout"):
        vf.append("fade=t=out:st=%.3f:d=%.2f" % (L - o["fadeout"], o["fadeout"]))
    g = o.get("grade", GRADE["all"])
    if g:
        vf.append(g)
    if GRADE["vignette"] and o.get("vignette", True):
        vf.append("vignette=angle=PI/5.5")
    if o.get("hold"):  # freeze the last frame (the capture ends before the cut does)
        vf.append("tpad=stop_mode=clone:stop_duration=%.3f" % o["hold"])
    af = ["volume=%.1fdB" % o.get("gain", 0.0)]
    if o.get("hold"):
        af.append("apad")
    if sp != 1.0:
        af.insert(0, "asetrate=48000*%.4f,aresample=48000" % sp)  # slow-mo: the sound drops with it
    if o.get("afadeout"):
        af.append("afade=t=out:st=%.3f:d=%.2f" % (L - o["afadeout"], o["afadeout"]))
    run(["ffmpeg", "-y", "-v", "error", "-ss", "%.3f" % t0, "-t", "%.3f" % (src_len + 0.25), "-i", src,
         "-vf", ",".join(vf), "-af", ",".join(af)] + _tl(L) + venc + aenc + [out])
    return out, L


def main():
    cap_dir, work, out = sys.argv[1], sys.argv[2], sys.argv[3]
    share = sys.argv[sys.argv.index("--share") + 1] if "--share" in sys.argv else ""
    os.makedirs(work, exist_ok=True)
    cut = sys.argv[sys.argv.index("--cut") + 1] if "--cut" in sys.argv else os.path.join(os.path.dirname(__file__), "cut_v1.json")
    plan = json.load(open(cut, encoding="utf8"))
    cuts = plan["cuts"]
    GRADE["all"] = plan.get("grade", "")
    GRADE["vignette"] = bool(plan.get("vignette", False))
    # Every piece a whole number of frames, snapped on the cut list's own running time, so the
    # pictures never drift off the music (3.33 s at 60 fps would round to 3.333 every time).
    ix = {"shot": 3, "card": 2, "black": 1, "title": 1, "titleseq": 1, "ph": 2, "portraits": 1}
    run_t = 0.0
    done_f = 0
    for c in cuts:
        k = ix[c[0]]
        v = c[k]
        if isinstance(v, str):  # v4: "@<s>" / "@b<bar>": the piece runs until that point of the edit
            run_t = tparse(v, plan)
        else:
            run_t += float(v)
        f = int(round(run_t * FPS)) - done_f
        done_f += f
        c[k] = f / float(FPS)
    pieces = []
    total = 0.0
    for i, c in enumerate(cuts):
        # v5: a piece is re-rendered only when its spec (or the grade, or its capture) changed
        src = cap_path(cap_dir, str(c[1])) if c[0] == "shot" else ""
        key = json.dumps([c, GRADE, os.path.getmtime(src) if src and os.path.exists(src) else 0])
        kf = os.path.join(work, "p%02d.key" % i)
        po = os.path.join(work, "p%02d.mov" % i)
        if os.path.exists(kf) and os.path.exists(po) and open(kf).read() == key and c[0] != "titleseq":
            p, L = po, c[{"shot": 3, "card": 2, "black": 1, "title": 1, "ph": 2, "portraits": 1}[c[0]]]
        else:
            p, L = render_piece(i, c, cap_dir, work)
            open(kf, "w").write(key)
        pieces.append(p)
        print("%5.2f  %-6s %s" % (total, c[0], c[1] if c[0] != "black" else ""))
        total += L
    lst = os.path.join(work, "list.txt")
    with open(lst, "w") as f:
        for p in pieces:
            f.write("file '%s'\n" % p.replace("\\", "/"))
    body = os.path.join(work, "body.mov")
    run(["ffmpeg", "-y", "-v", "error", "-f", "concat", "-safe", "0", "-i", lst, "-c", "copy", body])
    if plan.get("mix") == "v4":
        mixed = mix_v4(plan, body, total, work)
        subs = render_subs(plan, work)
        ins = ["-i", body, "-i", mixed]
        vf = "[0:v]null[v0]"
        for j, (png, a, b) in enumerate(subs):
            ins += ["-loop", "1", "-framerate", str(FPS), "-t", "%.3f" % total, "-i", png]
            vf += ";[v%d][%d:v]overlay=0:0:enable='between(t,%.3f,%.3f)'[v%d]" % (j, j + 2, a, b, j + 1)
        # v5: the master's loudness, two-pass linear loudnorm (plan "loudness": [I LUFS, TP dBTP]; default
        # -14 / -1.5, a streaming master) instead of only the limiter (v4's masters came out near -7 LUFS)
        li, ltp = plan.get("loudness", [-14.0, -1.5])
        if plan.get("loudness_static"):
            # v7: a static gain + a true-peak-safe limiter, the gain found by measuring (ebur128 gates out the
            # silence, so it is the loud parts that are normalised), then the "silence" windows zeroed again
            # after the limiter: nothing (no loudnorm's dynamic lift, no dither, no noise) reaches them.
            sil = _silences(plan)
            zero = "".join(",volume=volume=0:enable='between(t,%.3f,%.3f)'" % (a + 0.03, b - 0.03) for a, b in sil)
            i0, _ = _loudness(mixed)
            g, ceil = li - i0, ltp - 0.5
            lim = os.path.join(work, "mix_v7_master.wav")
            for it in range(6):
                run(["ffmpeg", "-y", "-v", "error", "-i", mixed, "-af",
                     "volume=%.3fdB,alimiter=limit=%.5f:attack=2:release=80:level=false:latency=1%s" % (g, 10 ** (ceil / 20), zero),
                     "-c:a", "pcm_f32le", lim])
                run(["ffmpeg", "-y", "-v", "error", "-i", lim, "-c:a", "aac", "-b:a", "256k", os.path.join(work, "aac_probe.m4a")])
                i1, tp1 = _loudness(os.path.join(work, "aac_probe.m4a"))
                print("LOUDNESS pass %d: gain %+.2f dB, ceiling %.2f dBFS -> %.2f LUFS, %.2f dBTP (after AAC)" % (it, g, ceil, i1, tp1))
                if abs(i1 - li) <= 0.15 and tp1 <= ltp + 0.05:
                    break
                g += li - i1
                if tp1 > ltp + 0.05:
                    ceil -= tp1 - ltp + 0.1
            # (the picture encoded on its own, then the measured AAC muxed in untouched: one graph with both
            # dropped 28 s of audio packets in testing, and this way the delivered sound is the one measured)
            vid = os.path.join(work, "master_video.mp4")
            run(["ffmpeg", "-y", "-v", "error"] + ins + ["-filter_complex", vf, "-map", "[v%d]" % len(subs), "-an",
                 "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p", "-r", str(FPS), "-t", "%.3f" % total, vid])
            run(["ffmpeg", "-y", "-v", "error", "-i", vid, "-i", os.path.join(work, "aac_probe.m4a"), "-map", "0:v", "-map", "1:a",
                 "-c", "copy", "-movflags", "+faststart", "-t", "%.3f" % total, out])
            print("MASTER %s (%.1f s)" % (out, total))
            return
        r = subprocess.run(["ffmpeg", "-v", "info", "-i", mixed, "-af",
                            "loudnorm=I=%.1f:TP=%.1f:LRA=11:print_format=json" % (li, ltp), "-f", "null", "-"],
                           capture_output=True, text=True)
        js = r.stderr[r.stderr.rfind("{"):r.stderr.rfind("}") + 1]
        m = json.loads(js)
        vf += (";[1:a]loudnorm=I=%.1f:TP=%.1f:LRA=11:measured_I=%s:measured_TP=%s:measured_LRA=%s:measured_thresh=%s:"
               "offset=%s:linear=true,alimiter=limit=%.4f:attack=2:release=60:level=false,aresample=48000[a]") % (
               li, ltp, m["input_i"], m["input_tp"], m["input_lra"], m["input_thresh"], m["target_offset"], 10 ** ((ltp - 0.3) / 20))
        print("LOUDNESS in %s LUFS / %s dBTP -> %.1f LUFS" % (m["input_i"], m["input_tp"], li))
        run(["ffmpeg", "-y", "-v", "error"] + ins + ["-filter_complex", vf, "-map", "[v%d]" % len(subs), "-map", "[a]",
             "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p", "-r", str(FPS),
             "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", "-t", "%.3f" % total, out])
        print("MASTER %s (%.1f s)" % (out, total))
        return
    # The music: pieces of the track end to end (None: silence), each with a short fade at its seams.
    ins = []
    fc = []
    labels = []
    for j, mp in enumerate(plan["music"]):
        s, L = mp.get("from"), mp["len"]
        if s is None:
            fc.append("anullsrc=r=48000:cl=stereo,atrim=0:%.3f[m%d]" % (L, j))
        else:
            ins += ["-ss", "%.4f" % s, "-t", "%.5f" % L, "-i", MUSIC]
            k = len(ins) // 6
            f = "[%d:a]aresample=48000,aformat=channel_layouts=stereo,volume=%.1fdB" % (k, mp.get("gain", 0.0) + plan.get("music_gain", 0.0))
            if mp.get("fadein"):
                f += ",afade=t=in:d=%.2f" % mp["fadein"]
            f += ",afade=t=out:st=%.3f:d=%.2f" % (L - mp.get("fadeout", 0.03), mp.get("fadeout", 0.03))
            fc.append(f + "[m%d]" % j)
        labels.append("[m%d]" % j)
    fc.append("".join(labels) + "concat=n=%d:v=0:a=1[mus]" % len(labels))
    if plan.get("mix") == "front":
        # v3: the music up front, the game under it; the music dips only in the plan's "duck" windows
        # ([edit start, end, dB]: a key scream or line), with short ramps in and out.
        terms = ["%.2f*clip((t-%.3f)/0.12,0,1)*clip((%.3f-t)/0.3,0,1)" % (db, s, e) for s, e, db in plan.get("duck", [])]
        fc.append("[mus]volume=volume='pow(10,(%s)/20)':eval=frame[duck]" % ("+".join(terms) if terms else "0"))
        fc.append("[0:a]volume=%.1fdB[game]" % plan.get("game_gain", 0.0))
    else:
        # duck the music under the game (radio, screams, blasts): side-chain from the game audio
        fc.append("[0:a]asplit=2[g1][g2]")
        fc.append("[mus][g1]sidechaincompress=threshold=0.04:ratio=6:attack=20:release=400:makeup=1[duck]")
        fc.append("[g2]volume=%.1fdB[game]" % plan.get("game_gain", 0.0))
    fc.append("[game][duck]amix=inputs=2:normalize=0,alimiter=limit=0.95[a]")
    run(["ffmpeg", "-y", "-v", "error", "-i", body] + ins + ["-filter_complex", ";".join(fc),
         "-map", "0:v", "-map", "[a]", "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", "-t", "%.3f" % total, out])
    print("MASTER %s (%.1f s)" % (out, total))
    if share:
        # <= 20 MB: two-pass at a bitrate that fits, 1280x720, AAC 128k
        kbps = int((19.0 * 8192) / total) - 128
        for ps in (1, 2):
            run(["ffmpeg", "-y", "-v", "error", "-i", out, "-vf", "scale=1280:720:flags=lanczos", "-c:v", "libx264",
                 "-preset", "slow", "-b:v", "%dk" % kbps, "-pass", str(ps), "-passlogfile", os.path.join(work, "x264pass")]
                + (["-an", "-f", "mp4", "NUL"] if ps == 1 else ["-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart", share]))
        print("SHARE %s (%d kbps video)" % (share, kbps))


if __name__ == "__main__":
    main()
