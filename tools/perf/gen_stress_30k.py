#!/usr/bin/env python3
"""STRESS: 30,000 BETA on THE DUSTBOWL, no allies, your TSF alone (the Developer 2026-12-23).
Writes data/debug_scenes_stress.json (the menu's free play) and tools/perf/stress_30k_scenes.json: stress30k_<n> for each size, thin CULLING-style herds over 15 x 14.5 km,
your machine flown on rails through them. Run with --debug-scenes-file=<it> --debug-scene=stress30k_30000."""
import json, math, os, random
HERE = os.path.dirname(os.path.abspath(__file__))
SX, SZ = 0, 6000  # start, facing north (ahead = -z)
MIX = {"tank": 0.55, "warrior": 0.20, "grappler": 0.21, "destroyer": 0.04}
NX, NZ = 9, 8
ROUTE = [[0, 6000], [-1500, 4500], [-3200, 3000], [-3200, 500], [-1500, -1500], [1000, -2000], [2200, 0], [2200, 3000], [3500, 5500], [1000, 7600], [0, 6000]]


def scene(total, march=True):
    r = random.Random(3030)
    herds = NX * NZ
    out, left = [], total
    for i in range(herds):
        cx = -7500 + 15000 * (i % NX + 0.5) / NX + r.uniform(-350, 350)
        cz = -5000 + 14500 * (i // NX + 0.5) / NZ + r.uniform(-350, 350)
        n = left if i == herds - 1 else total // herds
        left -= n
        # (the whole map on the march, broadly south, each herd its own way and pace, 14-22 km/h: they leave it for you alone)
        walk = (round(r.uniform(4, 6), 1), round(180 + r.uniform(-35, 35)))
        m = n
        for k, s in list(MIX.items())[1:]:
            c = round(n * s)
            m -= c
            if c:
                out.append((k, c, cx, cz, walk, r))
        out.append(("tank", m, cx, cz, walk, r))
    beta = [{"kind": k, "count": c, "at": [round(x + r.uniform(-200, 200) - SX), round(SZ - z + r.uniform(-200, 200))],
             "spread": 650, "active": False, "dust": 1.0 if k == "tank" else 0.0,  # (one dust cloud a herd, not one a kind)
             **({"walk": w[0], "walk_dir": w[1]} if march else {})} for k, c, x, z, w, _ in out]
    assert sum(b["count"] for b in beta) == total
    return {"id": "stress30k_%d%s" % (total, "" if march else "_still"), "category": "FPS / PERFORMANCE", "sub": "STRESS & SPIKES",
            "name": "STRESS: %d BETA, THE DUSTBOWL, ALONE" % total, "about": "tools/perf/gen_stress_30k.py",
            "zone": "dustbowl", "start": {"x": SX, "z": SZ, "yaw": 0}, "weather": "clear",
            "player": {"state": "noe", "speed": 80, "invuln": True}, "wing": [], "allies": [], "beta": beta,
            "radio_script": False, "view": "chase",
            "bench": {"seed": 1337, "warm": 5.0, "duration": 60.0,
                      "auto": {"world": True, "speed": 80, "alt": 30, "fire": True, "path": ROUTE}}}


# VERSION 2 (the Developer 2026-12-23): 70% Tank-class, bunched in tight packs (they're small), the rest by the lore: Grapplers next,
# then Destroyer-class, a handful of Soldier-class, the odd lone Laser-class (and three Fort-class besides).
MIX2 = {"grappler": 0.193, "destroyer": 0.08, "warrior": 0.025}
LASERS2, PACKS2 = 60, 3


def beta2(total):
    r = random.Random(7070)
    herds = NX * NZ
    beta = []

    def add(kind, count, x, z, spread, walk, dust=0.0):
        beta.append({"kind": kind, "count": count, "at": [round(x - SX), round(SZ - z)], "spread": spread, "active": False,
                     "dust": dust, "walk": walk[0], "walk_dir": walk[1]})

    left = total
    for i in range(herds):
        cx = -7500 + 15000 * (i % NX + 0.5) / NX + r.uniform(-350, 350)
        cz = -5000 + 14500 * (i // NX + 0.5) / NZ + r.uniform(-350, 350)
        n = left if i == herds - 1 else total // herds
        left -= n
        walk = (round(r.uniform(4, 6), 1), round(180 + r.uniform(-35, 35)))
        c = {k: round(n * s) for k, s in MIX2.items()}
        nl = LASERS2 * (i + 1) // herds - LASERS2 * i // herds
        tanks = n - sum(c.values()) - nl
        add("grappler", c["grappler"], cx, cz, 420, walk, 1.0)
        add("destroyer", c["destroyer"], cx + r.uniform(-250, 250), cz + r.uniform(-250, 250), 200, walk)
        a0 = r.uniform(0, 360)
        for q in range(PACKS2):  # (each some 100 strong inside ~80 m, well apart)
            a = math.radians(a0 + 360 / PACKS2 * q + r.uniform(-25, 25))
            d = r.uniform(280, 520)
            px, pz = cx + math.sin(a) * d, cz + math.cos(a) * d
            add("tank", tanks // PACKS2 + (tanks % PACKS2 if q == 0 else 0), px, pz, 55, walk)
            if q == 0:
                add("warrior", c["warrior"], px, pz, 90, walk)
        if nl:
            add("laser", nl, cx + r.uniform(-200, 200), cz + r.uniform(-200, 200), 20, walk)
    assert sum(b["count"] for b in beta) == total
    return beta


json.dump({"presets": [scene(2000), scene(30000), scene(30000, False)]}, open(os.path.join(HERE, "stress_30k_scenes.json"), "w"), indent=1)

# FREE PLAY, in the game's DEBUG SCENES menu (data/debug_scenes_stress.json, DebugScenes.MORE_FILES): you at the controls, in
# the cockpit (F10 ends it and shows the numbers).
play = scene(30000)
play.update({"id": "stress30k_play", "name": "STRESS: 30,000 BETA", "view": "cockpit", "bench": {"seed": 1337, "warm": 5.0},
             "about": "THE DUSTBOWL with 30,000 BETA spread over it in thin herds (Tank, Soldier, Grappler and Destroyer-class), your TSF alone, no allies. Warm-up lock, then GO; F10 ends it and shows the results (invulnerable)."})
play2 = dict(play)
play2.update({"id": "stress30k_v2", "name": "STRESS: 30,000 BETA, TANK-CLASS PACKS", "beta": beta2(30000),
              "forts": [{"at": [-1800, 3200]}, {"at": [2600, 4200]}, {"at": [300, 6000]}],
              "about": "THE DUSTBOWL with 30,000 BETA on the march, 70% Tank-class in tight packs, then Grapplers, Destroyer-class, a few Soldier-class and lone Laser-class, three Fort-class besides. Your TSF alone. Warm-up lock, then GO; F10 ends it and shows the results (invulnerable)."})
with open(os.path.join(HERE, "..", "..", "data", "debug_scenes_stress.json"), "w", newline="\n") as f:
    f.write('{"_doc": "Written by tools/perf/gen_stress_30k.py: change that, not this.", "presets": [\n' + json.dumps(play) + ",\n" + json.dumps(play2) + "\n]}\n")
