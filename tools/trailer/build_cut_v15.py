"""Builds tools/trailer/cut_v15.json from cut_v14.json (docs/trailer_plan_v15.md), the Developer's notes on v14:
1. 0:07, the lobby: no chibi running about and jumping into a chair: your pilot walks into the briefing room and sits
   down (lobbysit: --lounge-test-trailersit, THE ROOMS), 1.5 beats (boardpad after it a half beat shorter, from later);
2. 0:34, the bombers: a group with its stick of bombs (stream4, the new formations) then the carpet's contrail fan and
   walls of blasts (carpet), half each;
3. the rockets / guns' firing sounds and 4. the MBT's crew v2: re-captured under their own names (allymlrs, allyhow,
   allygal), same in-points;
5. 1:34, the line: lineshld from 12.3 s (v14's 11.4 had a TSF through a Destroyer-class);
6. 0:56, the barrage: the new heavy shells and impacts on the beach (fleetshore), the fleet's other shots re-captured.
Run from the repo root: python tools/trailer/build_cut_v15.py [--fortmix v11]"""
import json
import sys

R = "tools/trailer/"
args = sys.argv[1:]
fort = "--fortmix" in args and args[args.index("--fortmix") + 1] == "v11"
base = json.load(open(R + ("cut_v14_fortv11.json" if fort else "cut_v14.json"), encoding="utf8"))
cuts = [c[:4] + [dict(c[4])] if c[0] == "shot" else list(c) for c in base["cuts"]]


def find(name, t=None):
    for i, c in enumerate(cuts):
        if c[0] == "shot" and c[1] == name and (t is None or abs(c[2] - t) < 0.01):
            return i
    raise SystemExit("no %s @ %s" % (name, t))


# 1. the lobby -> the briefing room, sitting down (1.5 beats; boardpad from 0.69 s later, 1.5 beats)
i = find("lounge")
cuts[i][1], cuts[i][2], cuts[i][3] = "lobbysit", 7.8, "@b2.25"
cuts[i][4] = {"grade": "", "vignette": False, "gain": -16.0, "zoom": 1.35, "zx": 0.5, "zy": 0.55}
j = find("boardpad")
cuts[j][2] = round(cuts[j][2] + 0.69, 2)
# 2. the bombers: the group's stick, then the carpet
i = find("stream4")
end = cuts[i][3]
cuts[i][2], cuts[i][3] = 14.0, "@b11.5"
cuts[i][4] = {k: v for k, v in cuts[i][4].items() if k == "gain"}
cuts[i][4].update({"zoom": 1.25, "zx": 0.6, "zy": 0.25})
cuts.insert(i + 1, ["shot", "carpet", 14.0, end, {"gain": cuts[i][4].get("gain", -6.0)}])
# 5. the line without the clip
i = find("lineshld", 11.4)
cuts[i][2] = 12.3
# 6. the barrage on the beach
i = find("fleet", 17.0)
cuts[i][1], cuts[i][2] = "fleetshore", 13.6

cut = dict(base)
cut["_doc"] = ("Trailer v15 cut (docs/trailer_plan_v15.md): v14's, with the pilot walking into the briefing room and sitting down, "
               "the bombers' stick and the carpet, the new heavy shells and impacts on the beach, the rockets / guns' firing sounds, "
               "the MBT's crew v2, the line without the clip; the Fort-class death's music %s." % (
                   "faded out (v11's: the alternate)" if fort else "faded to -7 dB"))
cut.pop("v14", None)
cut["v15"] = ["lobbysit", "stream4", "carpet", "fleet", "fleetshore", "fleetbar", "allymlrs", "allyhow", "allygal", "lineshld"]
cut["cuts"] = cuts
out = R + ("cut_v15_fortv11.json" if fort else "cut_v15.json")
json.dump(cut, open(out, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(cuts), "pieces ->", out)
