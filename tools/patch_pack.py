#!/usr/bin/env python
"""UPDATES AS A PATCH PACK (the Developer 2026-12-26): NDIV.pck stays as one release made it (the base); an update is
NDIV_patch.pck beside it, holding every file changed since that base. Our engine puts it over the base before anything is read
(tools/engine/README.md, "The patch pack"). Each patch counts from the base, never from the last patch: players need only the newest.

  python tools/patch_pack.py freeze builds/windows 0.7.13-alpha   makes that build's NDIV.pck the base (builds/base, base.json)
  python tools/patch_pack.py check                                the base in builds/base is the one the repo names (exit 1)
  python tools/patch_pack.py stamp <patch.pck>                    writes the base's ID at the patch's end: the engine checks it
  python tools/patch_pack.py zip builds/windows <out.zip>         the update's zip: the build without NDIV.pck, and without the
                                                                  modding kit's files that are the same as the base release's
tools/release/patch_base.json (in git) names the base; the pack itself is only in builds/base: keep it, it can't be made again.
"""
import hashlib, json, os, shutil, struct, sys, zipfile

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
BASE = "builds/base/NDIV.pck"
INFO = "tools/release/patch_base.json"
KIT = "mods/MODDING_KIT/"
MARK = b"NDIVBASE"


def pack_id(path):
    """The same as the engine's _get_pack_id (core/config/project_settings.cpp)."""
    n = os.path.getsize(path)
    with open(path, "rb") as f:
        head = f.read(40)
        assert head[:4] == b"GDPC" and struct.unpack("<I", head[4:8])[0] in (3, 4), "%s isn't a Godot 4 pack" % path
        f.seek(struct.unpack("<Q", head[32:40])[0])
        d = f.read(64)
    assert len(d) == 64, "%s is cut short" % path
    return hashlib.md5(struct.pack("<Q", n) + d).hexdigest()


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 24), b""):
            h.update(block)
    return h.hexdigest()


def files(folder):
    for d, _, fs in os.walk(folder):
        for n in sorted(fs):
            p = os.path.join(d, n)
            yield p, os.path.relpath(p, folder).replace("\\", "/")


def info():
    with open(INFO, encoding="utf8") as f:
        return json.load(f)


def freeze(folder, version):
    assert not os.path.exists(os.path.join(folder, "NDIV_patch.pck")), "%s is itself base + patch: freeze a whole export" % folder
    src = os.path.join(folder, "NDIV.pck")
    os.makedirs("builds/base", exist_ok=True)
    shutil.copyfile(src, BASE + ".new")
    d = {"version": version, "id": pack_id(BASE + ".new"), "sha256": sha256(BASE + ".new"),
         "kit": {r: sha256(p) for p, r in files(folder) if r.startswith(KIT)}}
    assert d["sha256"] == sha256(src), "the copy isn't the same as the pack"
    if os.path.exists(BASE) and pack_id(BASE) != d["id"]:  # (the old base's players may still need a patch)
        os.replace(BASE, "builds/base/NDIV_%s.pck" % info()["version"])
    os.replace(BASE + ".new", BASE)
    with open(INFO, "w", encoding="utf8", newline="\n") as f:
        json.dump(d, f, indent=1)
        f.write("\n")
    print("PATCH BASE: %s, id %s" % (version, d["id"]))


def check():
    if not os.path.exists(BASE):
        sys.exit("PATCH BASE: %s is missing (take NDIV.pck out of the %s zip)" % (BASE, info()["version"]))
    if pack_id(BASE) != info()["id"]:
        sys.exit("PATCH BASE: %s isn't %s's pack" % (BASE, info()["version"]))
    print(info()["version"])


def stamp(patch, base=BASE):
    with open(patch, "r+b") as f:
        f.seek(-40, 2)
        assert f.read(8) != MARK, "%s is stamped already" % patch
        f.seek(0, 2)
        f.write(MARK + pack_id(base).encode())


def update_zip(folder, out):
    kit = info()["kit"]
    left = 0
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, allowZip64=True) as z:
        for p, r in files(folder):
            if r == "NDIV.pck":
                continue
            if r in kit and sha256(p) == kit[r]:
                left += 1
                continue
            z.write(p, r, zipfile.ZIP_STORED if r.endswith(".pck") else None)  # (encrypted: doesn't get smaller)
    with zipfile.ZipFile(out) as z:
        bad = z.testzip()
        assert bad is None, bad
        assert "NDIV_patch.pck" in z.namelist() and "NDIV.exe" in z.namelist(), "no patch or no exe in the update"
        print("%d files, %d of the modding kit's left out as unchanged" % (len(z.namelist()), left))


if __name__ == "__main__":
    a = sys.argv[1:]
    todo = {"freeze": freeze, "check": check, "stamp": stamp, "zip": update_zip}
    if not a or a[0] not in todo:
        sys.exit(__doc__)
    todo[a[0]](*a[1:])
