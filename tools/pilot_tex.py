#!/usr/bin/env python
"""THE PILOTS' TEXTURES, SHARED AND COMPRESSED (the Developer 2026-12-16: "Yes, compress them").

Every hairstyle's .glb carries its own copy of its suit's and skin's pictures: 971 files in a build, 224 different, each
16-22 MB uncompressed on the graphics card. One copy of each now lives in assets/pilots/set4/shared/<md5>_<name>.png,
imported as BC7 (5.6 MB with its mipmaps; one used only for roughness and metal as BC1, 2.8 MB). The pack is encrypted, so it
doesn't zip: those are the sizes in the download too. tools/pilot_tex_import.gd, the import script of every pilot .glb and of the
LORE cockpit's Type-92 suits, points their materials at the shared copy with the same bytes; one with none keeps its own.

  python tools/pilot_tex.py            share and set up: run it after adding or changing a pilot .glb, then import
  python tools/pilot_tex.py --check    says what isn't shared yet (exit 1)
  python tools/pilot_tex.py --exclude  (export_release.sh) adds the copies nothing uses to the preset's exclude_filter
  python tools/pilot_tex.py --restore  puts the preset's exclude_filter back
"""
import fnmatch, glob, hashlib, json, os, re, shutil, struct, sys

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SET4 = "assets/pilots/set4"
SHARED = SET4 + "/shared"
PRESET = "export_presets.cfg"
KEPT = ".godot/pilot_tex_exclude.txt"  # the preset's own line, while an export runs
HOOK = "res://tools/pilot_tex_import.gd"
MIN_SIDE = 1024


def excludes():
    s = open(PRESET, encoding="utf8", newline="").read()
    return [x.strip() for x in re.search(r'exclude_filter="([^"]*)"', s)[1].split(",")]


def ships(p, ex):
    return not any(fnmatch.fnmatch(p, e) for e in ex)


def md5(p):
    return hashlib.md5(open(p, "rb").read()).hexdigest()


def side(p):
    b = open(p, "rb").read(32)
    if b[:4] == b"\x89PNG":
        return min(struct.unpack(">2I", b[16:24]))
    from PIL import Image
    return min(Image.open(p).size)


def put(path, pairs):
    s = open(path, encoding="utf8", newline="").read()
    t = s
    for k, v in pairs.items():
        t, n = re.subn(r"(?m)^" + re.escape(k) + r"=[^\r\n]*", lambda m: k + "=" + v, t)
        assert n == 1, (path, k, n)
    if t != s:
        open(path, "w", encoding="utf8", newline="").write(t)
        return 1
    return 0


BC7 = {"compress/mode": "2", "compress/high_quality": "true", "compress/normal_map": "0", "detect_3d/compress_to": "0"}


def glbs(ex):
    return [p for p in sorted(x.replace("\\", "/") for x in glob.glob(SET4 + "/*.glb") + glob.glob("assets/cockpit/type92_*male.glb"))
            if ships(p, ex) and os.path.exists(p + ".import")]


def pictures(ex):
    out = []
    for p in sorted(x.replace("\\", "/") for e in ("png", "jpg") for x in glob.glob("%s/*.%s" % (SET4, e)) + glob.glob("assets/cockpit/type92_*male_*.%s" % e)):
        if ships(p, ex) and side(p) >= MIN_SIDE:
            out.append((p, md5(p)))
    return out


def shared():
    return {os.path.basename(p)[:12]: p.replace("\\", "/") for p in glob.glob(SHARED + "/*.*") if not p.endswith(".import")}


def plain(ex):
    """The shared pictures used for roughness, metal and occlusion only: BC1 does for them."""
    use = {}
    for g in glbs(ex):
        b = open(g, "rb").read()
        n = struct.unpack("<I", b[12:16])[0]
        j = json.loads(b[20:20 + n])

        def key(t):
            tx = j["textures"][t["index"]]
            im = j["images"][tx["source"] if "source" in tx else tx["extensions"]["EXT_texture_webp"]["source"]]
            v = j["bufferViews"][im["bufferView"]]
            o = 28 + n + v.get("byteOffset", 0)
            return hashlib.md5(b[o:o + v["byteLength"]]).hexdigest()[:12]

        for m in j.get("materials", []):
            q = m.get("pbrMetallicRoughness", {})
            for k, t in (("c", q.get("baseColorTexture")), ("r", q.get("metallicRoughnessTexture")), ("n", m.get("normalTexture")),
                    ("r", m.get("occlusionTexture")), ("c", m.get("emissiveTexture"))):
                if t:
                    use.setdefault(key(t), set()).add(k)
    return {k for k, v in use.items() if v == {"r"}}


def setup(check):
    ex = excludes()
    have = shared()
    made = imp = 0
    missing = []
    for p, h in pictures(ex):
        if h[:12] not in have:
            missing.append(p)
            if not check:
                os.makedirs(SHARED, exist_ok=True)
                q = "%s/%s_%s" % (SHARED, h[:12], os.path.basename(p))
                shutil.copyfile(p, q)
                s = open(p + ".import", encoding="utf8").read()
                params = s[s.index("[params]"):]
                open(q + ".import", "w", encoding="utf8", newline="").write(
                    '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://%s"\n\n%s' % (q, params))
                put(q + ".import", dict(BC7, **{"mipmaps/generate": "true"}))
                have[h[:12]] = q
                made += 1
    unset = [p for p in glbs(ex) if 'import_script/path="%s"' % HOOK not in open(p + ".import", encoding="utf8").read()]
    if check:
        for p in missing + unset:
            print("not shared:", p)
        print("PILOT TEX: %d shared pictures, %d not shared, %d .glb without the import script" % (len(have), len(missing), len(unset)))
        return 1 if missing or unset else 0
    for p in unset:
        s = open(p + ".import", encoding="utf8").read()
        old = re.search(r'import_script/path="([^"]*)"', s)[1]
        if old:
            print("has an import script of its own, left as it is:", p, old)
            continue
        imp += put(p + ".import", {"import_script/path": '"%s"' % HOOK})
    for k in plain(ex) & set(have):
        put(have[k] + ".import", {"compress/high_quality": "false"})
    # the cockpit's own big pictures: in place, nothing shares them (the iris masks: grey and lossless, sampled texel by texel)
    solo = [x.replace("\\", "/") for x in glob.glob("assets/cockpit/*.png")]
    n = 0
    for p in solo:
        if ships(p, ex) and os.path.exists(p + ".import") and not re.search(r"type92_(fe)?male_", p) and side(p) >= MIN_SIDE:
            n += put(p + ".import", BC7)
    print("PILOT TEX: %d pictures shared (%d new), %d .glb set, %d cockpit pictures set. Now import." % (len(have), made, imp, n))
    return 0


def exclude():
    restore()  # (one left by an export cut short)
    have = shared()
    ex = excludes()
    drop = [p for p, h in pictures(ex) if h[:12] in have]
    s = open(PRESET, encoding="utf8", newline="").read()
    m = re.search(r'exclude_filter="([^"]*)"', s)
    if not os.path.exists(KEPT):
        open(KEPT, "w", encoding="utf8", newline="").write(m[1])
    open(PRESET, "w", encoding="utf8", newline="").write(s[:m.end(1)] + ", " + ", ".join(drop) + s[m.end(1):])
    open(".godot/pilot_tex_dropped.txt", "w", encoding="utf8").write("\n".join(drop))
    print("PILOT TEX: %d copies left out of the build" % len(drop))
    return 0


def restore():
    if os.path.exists(KEPT):
        s = open(PRESET, encoding="utf8", newline="").read()
        m = re.search(r'exclude_filter="([^"]*)"', s)
        open(PRESET, "w", encoding="utf8", newline="").write(s[:m.start(1)] + open(KEPT, encoding="utf8", newline="").read() + s[m.end(1):])
        os.remove(KEPT)
    return 0


if __name__ == "__main__":
    a = sys.argv[1:]
    sys.exit(exclude() if "--exclude" in a else restore() if "--restore" in a else setup("--check" in a))
