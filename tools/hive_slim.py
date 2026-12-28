#!/usr/bin/env python
"""The voxel hive's mesh made lighter (perf 2026-12-24): python tools/hive_slim.py [data/zones/hive_voxel_mesh.bin ...]

Marching cubes cuts a flat wall into 4 m squares like everything else. Here each chunk is thinned (tools/hive_slim/slim.cpp: meshoptimizer)
to what keeps the surface within ERR m of where it was and the baked shading (the normals, the crevices, the conduits' lines, the bone) about
as it was; a chunk's edges aren't touched, so no crack opens between two tiles. tools/gen_hive_voxel.py runs it on what it makes; run on a file
that's been through it already (packed "h..."), it leaves it alone. Needs MSVC and the Godot source (GODOT_SRC); without them the
generator writes the full mesh and says so. The dll is built once, into the temp folder."""
import ctypes
import hashlib
import os
import struct
import subprocess
import sys
import tempfile
import zlib
from concurrent.futures import ThreadPoolExecutor

import numpy as np
import zstandard

HERE = os.path.dirname(os.path.abspath(__file__))
GODOT_SRC = os.environ.get("GODOT_SRC", r"C:\Claude Code\godot-src\godot")
VCVARS = r"C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat"
ERR = (0.22, 0.7, 2.0)  # m: how far each LOD's surface may move
# m each is worth: a whole 0..1 of it out counts like the surface being this far off
W_NORMAL, W_AO, W_DEPTH, W_LINE, W_GROWN = 0.9, 1.6, 0.5, 1.2, 1.0  # (W_LINE: a metre off a conduit's line: at 0.35, and judged to 7 m only, the drawn line kinked)


def lib():
    src = os.path.join(HERE, "hive_slim", "slim.cpp")
    mo = os.path.join(GODOT_SRC, "thirdparty", "meshoptimizer")
    if not (os.path.isfile(VCVARS) and os.path.isfile(os.path.join(mo, "simplifier.cpp"))):
        return None
    tag = hashlib.md5(open(src, "rb").read()).hexdigest()[:10]
    out = os.path.join(tempfile.gettempdir(), "ndiv_hive_slim_" + tag)
    dll = os.path.join(out, "slim.dll")
    if not os.path.isfile(dll):
        os.makedirs(out, exist_ok=True)
        srcs = [src] + [os.path.join(mo, f) for f in ("simplifier.cpp", "allocator.cpp", "vcacheoptimizer.cpp", "vfetchoptimizer.cpp", "indexgenerator.cpp")]
        bat = os.path.join(out, "build.bat")
        with open(bat, "w") as fh:
            fh.write('@call "%s" >nul\n@cl /nologo /O2 /EHsc /LD /I"%s" %s /Fe:slim.dll\n' % (VCVARS, mo, " ".join('"%s"' % s for s in srcs)))
        r = subprocess.run(["cmd", "/c", bat], cwd=out, capture_output=True, text=True)
        if not os.path.isfile(dll):
            print("  hive_slim: didn't build:\n" + r.stdout[-800:] + r.stderr[-400:])
            return None
    d = ctypes.CDLL(dll)
    d.slim.restype = ctypes.c_size_t
    return d


def slim_chunk(d, lod, chunk):
    c, r, v, nn, cu, ix = chunk
    if len(ix) < 36:
        return chunk
    ext = float((v.max(axis=0) - v.min(axis=0)).max())
    line = np.clip((cu[:, 2].astype(np.float32) / 255.0 * 2.0 - 1.0) * 24.0, -24.0, 24.0)
    attr = np.column_stack([nn, cu[:, 0] / 255.0, cu[:, 1] / 255.0, line, cu[:, 3] / 255.0]).astype(np.float32)
    k = (1.0, 2.0, 4.0)[lod]
    w = (np.array([W_NORMAL] * 3 + [W_AO, W_DEPTH, W_LINE, W_GROWN], np.float32) * k / ext).astype(np.float32)
    v = np.ascontiguousarray(v, np.float32)
    ix = np.ascontiguousarray(ix, np.uint32)
    oi = np.empty(len(ix), np.uint32)
    rm = np.empty(len(v), np.uint32)
    nv, e = ctypes.c_size_t(), ctypes.c_float()
    P = lambda a: a.ctypes.data_as(ctypes.c_void_p)
    n = d.slim(P(v), P(attr), ctypes.c_size_t(attr.shape[1]), P(w), ctypes.c_size_t(len(v)), P(ix), ctypes.c_size_t(len(ix)),
               ctypes.c_float(ERR[lod]), P(oi), P(rm), ctypes.byref(nv), ctypes.byref(e))
    if n == 0:
        return chunk
    keep = rm != 0xFFFFFFFF
    order = np.empty(nv.value, np.int64)
    order[rm[keep]] = np.nonzero(keep)[0]
    return c, r, v[order], np.ascontiguousarray(nn[order]), np.ascontiguousarray(cu[order]), oi[:n].copy()


def slim_all(chunks):
    """[(section, LOD, chunk)] -> the same, lighter."""
    if os.environ.get("HIVE_RAW"):  # (kept as it was cut too, to try settings on without the bake)
        open(os.environ["HIVE_RAW"], "wb").write(mesh_bytes(chunks))
    d = lib()
    if d is None:
        print("  hive_slim: no MSVC or no Godot source here: the mesh stays as it was cut")
        return chunks
    with ThreadPoolExecutor(max(2, (os.cpu_count() or 4) // 2)) as ex:  # (the work's in C++, out of Python's lock)
        got = list(ex.map(lambda q: (q[0], q[1], slim_chunk(d, q[1], q[2])), chunks))
    for lod in range(3):
        a = sum(len(q[2][5]) for q in chunks if q[1] == lod) // 3
        b = sum(len(q[2][5]) for q in got if q[1] == lod) // 3
        print("  LOD %d: %d -> %d triangles (%.0f%%)" % (lod, a, b, 100.0 * b / max(a, 1)))
    return got


def pack(magic, raw):
    """magic: "H..." zlib, "h..." zstd (VoxelTunnels._unpack)."""
    return b"h" + magic[1:] + struct.pack("<I", len(raw)) + zstandard.ZstdCompressor(level=19, threads=-1).compress(raw)


def unpack(blob):
    return zlib.decompress(blob[8:]) if blob[:1] == b"H" else zstandard.ZstdDecompressor().decompress(blob[8:], max_output_size=struct.unpack("<I", blob[4:8])[0])


def read_mesh(raw):
    n, o, out = struct.unpack_from("<I", raw, 0)[0], 4, []
    for _ in range(n):
        x, y, z, r, lod, sec, nv, ni = struct.unpack_from("<4f4I", raw, o)
        o += 32
        v = np.frombuffer(raw, "<f4", nv * 3, o).reshape(-1, 3)
        nn = np.frombuffer(raw, "<f4", nv * 3, o + nv * 12).reshape(-1, 3)
        cu = np.frombuffer(raw, "u1", nv * 4, o + nv * 24).reshape(-1, 4)
        ix = np.frombuffer(raw, "<u4", ni, o + nv * 28)
        o += nv * 28 + ni * 4
        out.append((sec, lod, ((x, y, z), r, v, nn, cu, ix)))
    return out


def mesh_bytes(chunks):
    out = [struct.pack("<I", len(chunks))]
    for sec, lod, (c, r, v, nn, cu, ix) in chunks:
        out += [struct.pack("<4fIIII", c[0], c[1], c[2], r, lod, sec, len(v), len(ix)), v.tobytes(), nn.tobytes(), cu.tobytes(), ix.astype("<u4").tobytes()]
    return b"".join(out)


def main():
    for p in sys.argv[1:] or [os.path.join(HERE, "..", "data", "zones", "hive_voxel_mesh.bin")]:
        blob = open(p, "rb").read()
        if blob[:1] == b"h":
            print("%s: done already" % os.path.basename(p))
            continue
        raw = unpack(blob)
        magic = b"H" + blob[1:4]
        if magic == b"HVM2":
            raw = mesh_bytes(slim_all(read_mesh(raw)))
        new = pack(magic, raw)
        with open(p, "wb") as fh:
            fh.write(new)
        print("%s: %.1f -> %.1f MB (%.1f unpacked)" % (os.path.basename(p), len(blob) / 1e6, len(new) / 1e6, len(raw) / 1e6))


if __name__ == "__main__":
    main()
