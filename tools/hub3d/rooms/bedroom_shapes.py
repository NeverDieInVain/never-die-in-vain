"""The eight bedrooms' shapes (the Developer 2026-10-18: "you pick bedroom layout"; the coordinator's assignment, the
even rooms mirrored): each room's architecture option from rooms/bedroom_shape_options.py (written for family A: bed west,
locker east), mirrored east-west about the room's centre for rooms 2, 4, 6, 8 (family B: bed east, locker west).
Used by rooms/bedroom_<n>_plans.py (tools/hub3d/plans.py: the paint-over) and tools/hub3d/layout.py (config "shape":
the build)."""
import copy, os, runpy

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = runpy.run_path(os.path.join(HERE, "bedroom_shape_options.py"))
ASSIGN = {1: "window_bay", 2: "bed_alcove", 3: "l_shape", 4: "loft", 5: "bed_alcove", 6: "window_bay", 7: "loft", 8: "l_shape"}
CX = BASE["XW"] + BASE["XE"]  # (x -> CX - x mirrors about the room's centre)


def _mx(box):
    (x0, y0, z0), (x1, y1, z1) = box
    return [[CX - x1, y0, z0], [CX - x0, y1, z1]]


def plan_for(n):
    o = copy.deepcopy(BASE["PLANS"][ASSIGN[n]])
    o["auto_remove"] = True
    o["keep"] = [k for k in ("desk", "chair") if k not in o.get("remove", [])]  # (the desk use stays)
    if n % 2 == 0:
        for a in o.get("add", []):
            a["box"] = _mx(a["box"])
        o["holes"] = [_mx(h) for h in o.get("holes", [])]
        o["floors"] = [[CX - f[2], f[1], CX - f[0], f[3]] for f in o.get("floors", [])]
        o["labels"] = [[t, CX - x, z] for t, x, z in o.get("labels", [])]
        if "desk_at" in o:
            o["desk_at"] = [CX - o["desk_at"][0], o["desk_at"][1]]
        o["prompt"] = o["prompt"].replace("west", "WEST_").replace("east", "west").replace("WEST_", "east")
        o["title"] += " (mirrored)"
    return o
