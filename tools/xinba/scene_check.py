#!/usr/bin/env python3
"""Reads Godot's converted scenes (.scn, .res) WITHOUT loading them: every path and script-like name in each.
  python -I tools/xinba/scene_check.py <folder>      exit 1 if one names a script or a path outside his own textures"""
import pathlib, re, struct, sys
try:
    from compression import zstd  # (Python 3.14 on)
except ImportError:
    import zstandard as zstd

def unpack(b):
    if b[:4] == b"RSRC":
        return b
    if b[:4] != b"RSCC":
        raise ValueError("not a Godot resource")
    mode, block, total = struct.unpack_from("<III", b, 4)
    if mode != 2:
        raise ValueError(f"compression {mode}, not zstd")
    n = total // block + 1
    at, out = 16 + 4 * n, []
    for s in struct.unpack_from(f"<{n}I", b, 16):
        out.append(zstd.decompress(b[at:at + s])); at += s
    return b"".join(out)

bad = 0
for p in sorted(pathlib.Path(sys.argv[1]).rglob("*")):
    if p.suffix not in (".scn", ".res"):
        continue
    raw = unpack(p.read_bytes())
    paths = sorted({m.decode() for m in re.findall(rb"(?:res|user|uid|file|https?)://[\x20-\x7e]*", raw)})
    script = [w for w in (b"GDScript", b"CSharpScript", b"script/source", b".gd\0", b".gdc", b".cs\0", b"GDExtension", b".dll", b"Expression") if w in raw]
    odd = [x for x in paths if not re.match(r"^(uid://\w+|res://(assets/mods|\.godot/imported)/[^.][^:]*\.(png|webp|ctex|glb|scn)(::\w+)?)$", x)]
    bad += bool(script or odd)
    print(("BAD " if script or odd else "ok  ") + str(p), paths, script, odd)
sys.exit(1 if bad else 0)
