"""The clipping audit's exact overlaps, listed (scripts/iso_audit.gd's JSON): pairs of surfaces in one plane (under
EXACT mm apart), by room and the two things, the TSF's own plates left out (the mission model, its ShaderMaterial).

  python tools/iso/zfight_report.py <audit.json> [max mm, default 0.5]
"""
import json, sys, collections

d = json.load(open(sys.argv[1]))
EXACT = float(sys.argv[2]) if len(sys.argv) > 2 else 0.5


def nm(w):
    s = w.split("|")
    return s[0] or s[3] or (s[1] + "<" + s[2] + ">")


out = collections.defaultdict(lambda: [0, 0.0, None])
tot = 0.0
for f in d["found"]:
    if f["gap_mm"] > EXACT or "ShaderMaterial" in f["mat"]:
        continue
    if f["same"] and not nm(f["a"]).startswith("hh_"):
        continue  # (a prop's own doubled faces: the prop list's)
    k = (f["room"] if f["room"] == f["room_b"] else f["room"] + "+" + f["room_b"],) + tuple(sorted([nm(f["a"]), nm(f["b"])]))
    o = out[k]
    o[0] += 1
    o[1] += f["area"]
    o[2] = (f["at"], f["n"], f["mat"])
    tot += f["area"]
for k, o in sorted(out.items(), key=lambda x: -x[1][1]):
    print("%3d %7.2f m2  %s  e.g. at %s n %s %s" % (o[0], o[1], k, o[2][0], o[2][1], o[2][2]))
print("TOTAL %d pairs, %.2f m2 within %.1f mm" % (sum(o[0] for o in out.values()), tot, EXACT))
