#!/usr/bin/env python
"""A quick look at the voxel hive's rock without baking all of it: python tools/hive_look.py OUTDIR [name ...]

Carves only the tiles round a few spots (each kind of obstacle, the hall, the fork ...) with tools/gen_hive_voxel.py's own code, then has Godot
(tools/hive_look.gd: the game's rock shader and lamp, windowed) take a picture of each into OUTDIR. About a minute, against several for the whole
level. GODOT: the console exe. No props, no BETA: those are the tour's (--tunnel-tour)."""
import json
import math
import multiprocessing as mp
import os
import subprocess
import sys
import time

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_hive_voxel as v  # noqa: E402
import hive_slim  # noqa: E402

ROOT = v.ROOT
GODOT = os.environ.get("GODOT", r"C:\Claude Code\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe")
NEAR = 420.0  # m of rock ahead of each camera
# name: (tunnel, the obstacle's kind, which of them, m short of it, m up)
SPOTS = {"lintel": ("gate", "lintel", 0, 95, 22), "hump": ("nave", "hump", 0, 100, 14), "baffle": ("east", "baffle", 0, 90, 22), "iris": ("deep", "iris", 0, 110, 30),
         "pillars": ("nave", "pillars", 0, 130, 30), "fangs": ("deep", "fangs", 0, 130, 30), "close": ("deep", "lintel", 0, 45, 40), "warren": ("warren", "baffle", 1, 80, 22)}
CAVES = {"hall": ("hall", 0.55, 60), "fork": ("fork", 0.4, 30)}  # (cavern: how far out to stand, m up; looking across it)


def shoot(out):
    subprocess.run([GODOT, "--path", ROOT, "--windowed", "--resolution", "1280x720", "--position", "1900,600", "--audio-driver", "Dummy", "-s", "res://tools/hive_look.gd",
                    "--", "--look=" + out.replace("\\", "/")], timeout=90)


def main():
    out = os.path.abspath(sys.argv[1])
    only = [a for a in sys.argv[2:] if a != "--shoot"]
    if "--shoot" in sys.argv:  # (what's there already, again: a change to the shader only)
        return shoot(out)
    os.makedirs(out, exist_ok=True)
    t0 = time.time()
    for cav in v.CAVERNS:
        cav["pillars"] = v.clear_pillars(cav)
        cav["hang"] = v.hangers(cav)
    curves, boxes = v.prims()
    lo = np.floor(np.min([b[2] for b in boxes], axis=0) / v.TM) * v.TM
    cams = []
    for nm, (tn, kind, nth, back, up) in SPOTS.items():
        cv = curves[tn]
        obs = [o for o in cv["obs"] if o["t"] == kind]
        if not obs or (only and nm not in only):
            continue
        s1 = obs[min(nth, len(obs) - 1)]["s"]
        i0, i1 = (int(np.searchsorted(cv["s"], s)) for s in (s1 - back, s1))
        eye = cv["p"][i0] + cv["r"][i0] * float(v.lane_at(cv, cv["s"][i0])) + [0, up, 0]
        cams.append({"name": nm, "eye": eye.tolist(), "at": (cv["p"][i1] + [0, up + 8.0, 0]).tolist()})
    for nm, (cn, out_k, up) in CAVES.items():
        cav = next((c for c in v.CAVERNS if c["name"] == cn), None)
        if cav is None or (only and nm not in only):
            continue
        c = np.array(cav["c"], float)
        cams.append({"name": nm, "eye": (c + [cav["rx"] * out_k * 0.3, up, cav["rz"] * out_k]).tolist(), "at": (c + [-cav["rx"] * 0.5, up * 0.8, -cav["rz"] * 0.8]).tolist()})
    want = set()
    for c in cams:
        e, d = np.array(c["eye"]), np.array(c["at"]) - np.array(c["eye"])
        d /= np.linalg.norm(d)
        for t in np.arange(-60.0, NEAR, 60.0):
            m = e + d * t
            r = 60.0 + 0.55 * max(t, 0.0)
            a, b = (np.floor((m + s * min(r, 230.0) - lo) / v.TM).astype(int) for s in (-1, 1))
            want |= {(x, y, z) for x in range(a[0], b[0] + 1) for y in range(a[1], b[1] + 1) for z in range(a[2], b[2] + 1)}
    fields = {}
    cores = max(2, (os.cpu_count() or 4) - 4)
    with mp.Pool(cores, v.init_carve, (v.CAVERNS,)) as pool:
        for got in pool.imap_unordered(v.carve, [(k, lo + np.array(k) * v.TM) for k in sorted(want)], chunksize=2):
            if got is not None:
                fields[got[0]] = got[1]
    print("carved %d of %d, %.0f s" % (len(fields), len(want), time.time() - t0))
    kp = np.vstack([curves[tn["name"]]["p"] for tn in v.TUNNELS])
    kv = np.concatenate([np.full(len(curves[tn["name"]]["p"]), tn["k"]) for tn in v.TUNNELS])
    chunks = []
    with mp.Pool(cores, v.init_finish, (kp, kv) + v.lines_and_growth(curves)) as pool:
        for _key, _qd, _fl, lods in pool.imap_unordered(v.finish, ((k, lo + np.array(k) * v.TM, v.padded(fields, k)) for k in sorted(fields)), chunksize=1):
            if lods[0] is not None:
                chunks.append((0, 0, lods[0]))
    chunks = hive_slim.slim_all(chunks)
    with open(os.path.join(out, "look.bin"), "wb") as fh:
        fh.write(hive_slim.mesh_bytes(chunks))
    json.dump(cams, open(os.path.join(out, "cams.json"), "w"))
    print("meshed, %.0f s" % (time.time() - t0))
    shoot(out)
    print("done, %.0f s" % (time.time() - t0))


if __name__ == "__main__":
    main()
