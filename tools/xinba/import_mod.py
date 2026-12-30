#!/usr/bin/env python3
"""XINBA'S MOD, BUILT IN: brings his v4.1.7 (R9) into the project.

  python -I tools/xinba/import_mod.py <the mod's .zip> <Codex's folder>             his data, models, pictures, sounds -> xinba/
  python -I tools/xinba/import_mod.py <the mod's .zip> <Codex's folder> --scripts   his scripts -> scripts/xinba/ (ONCE: it writes
                                                                                    over what has been changed there since)

Nothing in the ZIP is run. The ZIP and every file taken must match the hashes of the version that was reviewed (2026-12-29).
Left out: his shared loader (XinbaModules.gd; the game starts his parts itself) and AGENTS.md (his notes to an AI).
The mod's folders keep their names under xinba/: the packs' tsf/, data/, patches/<pack>/, assets/, mod_assets/, audio/, and what
stood beside the game's .exe (NDIV_Research/, NDIV_SonicBoom/, XinbaLight/).
What changes in a file's text is only where things are:
  - a res:// path to a file of his -> the same under res://xinba/;
  - a gun's model: the pack holds only Godot's converted copy (.scn), so that is used, and its texture is taken back out of the
    .ctex as the picture inside it (tools/xinba/fix_guns.gd then points the one at the other);
  - in scripts: his script folders -> res://scripts/xinba/<research|performance|sonic|light>/, the .exe's folder -> res://xinba,
    his two autoloads -> children of ours (/root/Xinba).
"""
import hashlib, io, json, pathlib, posixpath, re, struct, sys, zipfile

ZIP_SHA = "89eb0806fc359fbcd5b2770fd2d33a9ab2d8672fb8869222cfc27c29648839f4"
ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "xinba"
KEEP = ("tsf/", "data/", "patches/", "assets/", "mod_assets/", "audio/")
LOOSE = ("NDIV_Research/", "NDIV_SonicBoom/", "XinbaLight/")
SKIP = ("NDIV_Research/Guide/", "NDIV_Research/AGENTS.md")  # (the pages for a web browser, made from the board)
CODE = {"NDIV_Research": "research", "NDIV_Performance": "performance", "NDIV_SonicBoom": "sonic", "XinbaLight": "light"}
RAW = '[remap]\n\nimporter="keep"\n'  # read raw at run time, exported as it is
TEX = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=0\nmipmaps/generate=true\ndetect_3d/compress_to=0\n'
WAV = '[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\n\n[params]\n\nforce/8_bit=false\nforce/mono=false\nforce/max_rate=false\nedit/trim=false\nedit/normalize=false\nedit/loop_mode=0\ncompress/mode=0\n'


def picture(b, name):
    """The PNG or WebP inside a .ctex (GST2, its first and biggest image)."""
    if b[:4] != b"GST2":
        sys.exit(f"{name}: not a Godot texture")
    fmt = struct.unpack_from("<I", b, 36)[0]
    if fmt not in (1, 2):
        sys.exit(f"{name}: texture data format {fmt} isn't a PNG or a WebP")
    d = b[56:56 + struct.unpack_from("<I", b, 52)[0]]
    if d[:4] == b"RIFF":
        return d, ".webp"
    if d[:8] == b"\x89PNG\r\n\x1a\n":
        return d, ".png"
    sys.exit(f"{name}: no picture found in it")


def put(top, f, b, note=None):
    p = top / f
    if ".." in f or top not in p.resolve().parents:
        sys.exit(f"{f}: a path outside {top}: stopped")
    p.parent.mkdir(parents=True, exist_ok=True)
    if not p.exists() or p.read_bytes() != b:
        p.write_bytes(b)
    if note and not p.with_name(p.name + ".import").exists():
        p.with_name(p.name + ".import").write_text(note, newline="\n")


def main():
    raw = pathlib.Path(sys.argv[1]).read_bytes()
    codex = pathlib.Path(sys.argv[2])
    if hashlib.sha256(raw).hexdigest() != ZIP_SHA:
        sys.exit("this isn't the ZIP that was reviewed: stopped")
    known = {}
    for l in open(codex / "file_map.jsonl", encoding="utf-8"):
        if l.strip():
            r = json.loads(l); known[r["path"]] = r["sha256"]
    for l in open(codex / "security_scripts.jsonl", encoding="utf-8"):
        if l.strip():
            r = json.loads(l); known[r["path"]] = r["sha256"]
    outer = zipfile.ZipFile(io.BytesIO(raw))

    def take(z, n, label):
        b = z.read(n)
        if known.get(label) != hashlib.sha256(b).hexdigest():
            sys.exit(f"{label}: not as reviewed: stopped")
        return b

    packs, moved = {}, {}
    for src in sorted(n for n in outer.namelist() if n.startswith("mods/") and n.endswith(".zip")):
        inner = zipfile.ZipFile(io.BytesIO(outer.read(src)))
        files = {i.filename: take(inner, i.filename, f"{src}!{i.filename}") for i in inner.infolist() if not i.is_dir()}
        packs[src[5:-4]] = files
        for f, b in files.items():
            if f.endswith(".import"):
                base = f[:-7]
                at = re.search(r'^path="res://([^"]+)"', b.decode("utf-8", "replace"), re.M).group(1)
                ext = ".scn" if at.endswith(".scn") else picture(files[at], at)[1]
                moved[base] = posixpath.splitext(base)[0] + ext
            elif f.startswith(KEEP) and not f.startswith("patches/"):
                moved[f] = f

    if "--scripts" in sys.argv:
        n = 0
        for f in outer.namelist():
            if not f.endswith((".gd", ".gdshader")) or f == "XinbaModules.gd":
                continue
            t = take(outer, f, f).decode("utf-8-sig").replace("\r\n", "\n")
            top, name = f.split("/", 1)
            t = t.replace('OS.get_executable_path().get_base_dir()', '"res://xinba"')
            for a, b in CODE.items():
                t = t.replace(f"res://{a}/", f"res://scripts/xinba/{b}/")
            t = t.replace("/root/XinbaResearch", "/root/Xinba/XinbaResearch").replace("/root/FrameStats", "/root/Xinba/FrameStats")
            t = re.sub(r'res://(mod_assets/|data/ndiv_|data/research/xb_|tsf/bmpt/|assets/sidearms/caws)', r'res://xinba/\1', t)
            put(ROOT / "scripts" / "xinba", f"{CODE[top]}/{name}", t.encode())
            n += 1
        print(f"IMPORTED {n} scripts into scripts/xinba")
        return

    def paths(b):
        return re.sub(r'res://([^"\s]+)', lambda m: "res://xinba/" + moved[m[1]] if m[1] in moved else m[0], b.decode("utf-8")).encode()

    n = 0
    for pack, files in packs.items():
        for f, b in files.items():
            if f.endswith(".import"):
                base = f[:-7]
                at = re.search(r'^path="res://([^"]+)"', b.decode("utf-8", "replace"), re.M).group(1)
                put(OUT, moved[base], files[at] if at.endswith(".scn") else picture(files[at], at)[0], None if at.endswith(".scn") else TEX)
            elif not f.startswith(KEEP):
                continue
            elif f.endswith((".json", ".tscn")):
                put(OUT, f, paths(b))
            else:
                put(OUT, f, b, WAV if f.endswith(".wav") else (RAW if f.endswith((".glb", ".png")) else None))
            n += 1
    for f in outer.namelist():
        if f.startswith(LOOSE) and not f.startswith(SKIP) and not f.endswith(("/", ".gd", ".gdshader", ".csv")):
            # (the rail gun's trigger is a gun's own report, Equipment.sound_takes: it loads as a resource)
            raw = WAV if f.endswith("rail_trigger.wav") else RAW
            put(OUT, f, take(outer, f, f), raw if f.endswith((".glb", ".png", ".webp", ".wav")) else None)
            n += 1
    print(f"IMPORTED {n} files from {len(packs)} packs into xinba")


main()
