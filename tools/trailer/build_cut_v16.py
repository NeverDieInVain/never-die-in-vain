"""Builds tools/trailer/cut_v16.json from cut_v15.json (docs/trailer_plan_v16.md), the Developer on v15: cut the
civilians walking down a street (mincrowd2, 0:17.13) and the briefing-room walk and sit (lobbysit, 0:07.42); in their
place "machines getting ready": PROLOGUE II's Hangar Four (the FIREFLIES prologue's hangar start, shots_v16.sh):
- 0:07.42-0:09.50 (1.5 beats): hgtour @ 6.4, the bays: the flight in its gantries, a machine stepping out of its bay;
- 0:17.13-0:18.52 (1 beat): hgdoor @ 46.6, the doors open, a machine walking out onto the pad, the column behind it.
Same slots and grid as v15 (on the beat).
Run from the repo root: python tools/trailer/build_cut_v16.py [--fortmix v11]"""
import json
import sys

R = "tools/trailer/"
args = sys.argv[1:]
fort = "--fortmix" in args and args[args.index("--fortmix") + 1] == "v11"
base = json.load(open(R + ("cut_v15_fortv11.json" if fort else "cut_v15.json"), encoding="utf8"))
cuts = [c[:4] + [dict(c[4])] if c[0] == "shot" else list(c) for c in base["cuts"]]


def find(name):
    for i, c in enumerate(cuts):
        if c[0] == "shot" and c[1] == name:
            return i
    raise SystemExit("no " + name)


i = find("lobbysit")
cuts[i][1], cuts[i][2] = "hgtour", 6.4
cuts[i][4] = {"gain": -8.0}
i = find("mincrowd2")
cuts[i][1], cuts[i][2] = "hgdoor", 46.6
cuts[i][4] = {"zoom": 1.12, "zx": 0.4, "zy": 0.5, "gain": -6.0}

cut = dict(base)
cut["_doc"] = ("Trailer v16 cut (docs/trailer_plan_v16.md): v15's, with the street crowd and the briefing-room sit replaced by "
               "Hangar Four (PROLOGUE II): the bays, a machine walking out; the Fort-class death's music %s." % (
                   "faded out (v11's: the alternate)" if fort else "faded to -7 dB"))
cut.pop("v15", None)
cut["v16"] = ["hgtour", "hgdoor"]
cut["cuts"] = cuts
out = R + ("cut_v16_fortv11.json" if fort else "cut_v16.json")
json.dump(cut, open(out, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(cuts), "pieces ->", out)
