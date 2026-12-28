"""A mod's textures and sounds load in place of the game's (NDIV-39; scripts/mods.gd, docs/MODDING.md "Replacing a
texture or a sound"). Builds four tiny test mods in a temp folder and starts the game headless once with --mods-probe on
every path they replace:

    ndiv_mt_plain_dir  folder mod, plain files: a 16x8 PNG, a 0.25 s WAV over a sound the game loops by its import
    ndiv_mt_plain_zip  zip mod, plain files: another of the game's own .ogg and .mp3 files, and a PNG that's junk
    ndiv_mt_godot_dir  folder mod, a Godot export's way: x.png.import + .godot/imported/<another texture's .ctex>,
                       x.wav.import + .godot/imported/<another sound's .sample>
    ndiv_mt_godot_zip  the same in a zip, one texture

Pass: each replaced path loads the mod's (its size, its length, the game's loop kept), the junk PNG the game's own.
Each target is one 0.7.9 loaded before any mod was in (mods.gd compiled the game's scripts with it): those stayed the
game's whatever a mod held.

    python tools/mod_media_check.py                   the project, with tools/godot_path.sh's Godot
    python tools/mod_media_check.py --exe <NDIV.exe>  an exported build (tools/export_release.sh step 4)
Prints one line per check and "MOD MEDIA CHECK: PASS|FAIL" last; exit 1 on a failure. Headless, about a minute.
"""
import os, re, shutil, struct, subprocess, sys, tempfile, wave, zipfile, zlib

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))


def godot():
    t = open(os.path.join(ROOT, "tools", "godot_path.sh"), encoding="utf-8").read()
    p = re.search(r'G="([^"]+)"', t).group(1)
    return re.sub(r"^/([a-z])/", lambda m: m.group(1).upper() + ":/", p)


def png(w, h):
    rows = b"".join(b"\x00" + bytes([200, 40, 40, 255]) * w for _ in range(h))
    chunk = lambda k, d: struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d) & 0xFFFFFFFF)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")


def wav(path, secs):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(22050)
        w.writeframes(b"\x00\x10" * int(22050 * secs))


def remap(res_path):
    """The game's imported file for res_path (its .import's path=, or the first path.<feature>=)."""
    t = open(os.path.join(ROOT, res_path + ".import"), encoding="utf-8").read()
    return re.search(r'^path(?:\.[a-z0-9]+)?="res://([^"]+)"', t, re.M).group(1)


def put(mod_dir, rel, data):
    p = os.path.join(mod_dir, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "wb").write(data)


def godot_way(mod_dir, target, donor, tag):
    """target's .import pointing at a copy of donor's imported file, as a Godot export of the mod has it."""
    src = remap(donor)
    ext = src.rsplit(".", 1)[1]
    typ = re.search(r'^type="([^"]+)"', open(os.path.join(ROOT, target + ".import"), encoding="utf-8").read(), re.M).group(1)
    imp = "ndiv_modtest_%s.%s" % (tag, ext)
    put(mod_dir, ".godot/imported/" + imp, open(os.path.join(ROOT, src), "rb").read())
    put(mod_dir, target + ".import", ('[remap]\n\nimporter="%s"\ntype="%s"\npath="res://.godot/imported/%s"\n'
                                      % ("texture" if typ == "CompressedTexture2D" else ext, typ, imp)).encode())


def manifest(mod_dir, mid, gv):
    put(mod_dir, "mod.json", ('{"id": "%s", "name": "%s", "version": "1.0", "author": "NDIV tests", "game_version": "%s"}' % (mid, mid, gv)).encode())


def main():
    exe = sys.argv[sys.argv.index("--exe") + 1] if "--exe" in sys.argv else ""
    tmp = tempfile.mkdtemp(prefix="ndiv_modmedia_")
    mods = os.path.join(tmp, "mods")
    ver = re.search(r'config/version="([^"]+)"', open(os.path.join(ROOT, "project.godot"), encoding="utf-8").read()).group(1)
    gv = ".".join(ver.split("-")[0].split(".")[:2])
    T = {  # what each path should load as afterwards
        "assets/sprites/pilot_heads.png": "plain 16x8",
        "audio/sfx/spark_buzz_loop.wav": "plain 0.25 s loop",
        "audio/sfx/a10_whine.ogg": "as audio/sfx/a10_spinup.ogg",
        "audio/sfx/latch_1.mp3": "as audio/sfx/mag_release_1.mp3",
        "assets/sprites/pilot_heads_gptc48.png": "the game's own",
        "assets/seawall/wall_face.png": "as assets/sprites/pilot_heads_hd.png",
        "audio/sfx/paint_splat_1.wav": "as audio/sfx/paint_splat_2.wav",
        "assets/sprites/pilot_heads_gpt48.png": "as assets/sprites/pilot_heads_gpt64.png",
    }
    try:
        d = os.path.join(mods, "ndiv_mt_plain_dir")
        put(d, "assets/sprites/pilot_heads.png", png(16, 8))
        os.makedirs(os.path.join(d, "audio/sfx"), exist_ok=True)
        wav(os.path.join(d, "audio/sfx/spark_buzz_loop.wav"), 0.25)
        d = os.path.join(tmp, "ndiv_mt_plain_zip")
        put(d, "audio/sfx/a10_whine.ogg", open(os.path.join(ROOT, "audio/sfx/a10_spinup.ogg"), "rb").read())
        put(d, "audio/sfx/latch_1.mp3", open(os.path.join(ROOT, "audio/sfx/mag_release_1.mp3"), "rb").read())
        put(d, "assets/sprites/pilot_heads_gptc48.png", b"this is not a picture, the game's own should load" * 4)
        d = os.path.join(mods, "ndiv_mt_godot_dir")
        godot_way(d, "assets/seawall/wall_face.png", "assets/sprites/pilot_heads_hd.png", "c")
        godot_way(d, "audio/sfx/paint_splat_1.wav", "audio/sfx/paint_splat_2.wav", "c")
        d = os.path.join(tmp, "ndiv_mt_godot_zip")
        godot_way(d, "assets/sprites/pilot_heads_gpt48.png", "assets/sprites/pilot_heads_gpt64.png", "d")
        for mid in ["ndiv_mt_plain_dir", "ndiv_mt_godot_dir"]:
            manifest(os.path.join(mods, mid), mid, gv)
        for mid in ["ndiv_mt_plain_zip", "ndiv_mt_godot_zip"]:
            src = os.path.join(tmp, mid)
            manifest(src, mid, gv)
            with zipfile.ZipFile(os.path.join(mods, mid + ".zip"), "w", zipfile.ZIP_DEFLATED) as z:
                for r, _, fs in os.walk(src):
                    for f in fs:
                        z.write(os.path.join(r, f), os.path.relpath(os.path.join(r, f), src).replace("\\", "/"))
        probes = sorted(set(list(T) + [v[3:] for v in T.values() if v.startswith("as ")]))
        ids = "ndiv_mt_plain_dir,ndiv_mt_plain_zip,ndiv_mt_godot_dir,ndiv_mt_godot_zip"
        cmd = ([exe] if exe else [godot(), "--path", ROOT]) + ["--headless", "--render-thread", "safe", "--audio-driver", "Dummy",
            "--quit-after", "30", "--", "--mods-dir=" + mods.replace("\\", "/"), "--mods=" + ids] + ["--mods-probe=res://" + p for p in probes]
        out = subprocess.run(cmd, cwd=os.path.dirname(exe) if exe else ROOT, capture_output=True, text=True, encoding="utf-8",
                             errors="replace", timeout=600).stdout
        got = {}
        for line in out.splitlines():
            m = re.match(r"MODS PROBE res://(\S+) .*?loads as (\S+)(?: (\d+x\d+))?(?: ([\d.]+) s)?( loop)?", line)
            if m:
                got[m.group(1)] = {"cls": m.group(2), "size": m.group(3), "len": m.group(4), "loop": bool(m.group(5)), "line": line}
        fails = 0
        for mid in ids.split(","):
            ok = ("MODS: loaded %s " % mid) in out
            fails += 0 if ok else 1
            print("%s  %s loaded" % ("PASS" if ok else "FAIL", mid))
        for p, want in T.items():
            g = got.get(p)
            ok = g is not None
            if ok and want.startswith("plain "):
                w = want.split()
                ok = g["cls"] in ("ImageTexture", "AudioStreamWAV") and (g["size"] == w[1] if "x" in w[1] else abs(float(g["len"] or 0) - float(w[1])) < 0.02)
                ok = ok and (g["loop"] if "loop" in w else True)
            elif ok and want.startswith("as "):
                d = got.get(want[3:])
                ok = (d is not None and d["cls"] == g["cls"] and (g["size"] or g["len"]) is not None and d["size"] == g["size"]
                      and (d["len"] is None) == (g["len"] is None) and abs(float(d["len"] or 0) - float(g["len"] or 0)) < 0.05)
            elif ok:
                ok = g["cls"] == "CompressedTexture2D" and ("MODS: res://%s: not a PNG" % p) in out
            fails += 0 if ok else 1
            print("%s  %s  %s  (%s)" % ("PASS" if ok else "FAIL", p, want, g["line"].split("loads as ")[1] if g else "no probe line"))
        if fails:
            print("\n".join(l for l in out.splitlines() if l.startswith(("MODS", "ERROR", "SCRIPT ERROR")))[:4000])
        print("MOD MEDIA CHECK: %s" % ("FAIL" if fails else "PASS"))
        return 1 if fails else 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
