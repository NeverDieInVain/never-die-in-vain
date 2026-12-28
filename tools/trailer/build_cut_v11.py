"""Builds tools/trailer/cut_v11.json from cut_v10.json (docs/trailer_plan_v11.md): v10's cut, beat grid, mix, radio,
music and silence kept exactly; only the captures showing the Fort-class's stinger are new (tools/trailer/shots_v11.sh,
same commands as v10's: the barb now shaded as the body's resting spike). The captures are found by name, the v11
folder first on edit.py's search path, so the cut list itself only changes its notes.
Run from the repo root: python tools/trailer/build_cut_v11.py"""
import json

R = "tools/trailer/"
v10 = json.load(open(R + "cut_v10.json", encoding="utf8"))
RESHOT = ["fortdeath2", "fortfp", "fortimpale", "fortsword2"]
used = {c[1] for c in v10["cuts"] if c[0] == "shot"}
assert set(RESHOT) <= used, set(RESHOT) - used
cut = dict(v10)
cut["_doc"] = ("Trailer v11 cut (docs/trailer_plan_v11.md): v10's cut piece for piece; the Fort-class's stinger shots (fortimpale, "
               "fortfp, fortsword2, the death fortdeath2) re-captured with the barb shaded as the body's resting spike.")
cut.pop("v10", None)
cut["v11"] = RESHOT
json.dump(cut, open(R + "cut_v11.json", "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
n = sum(1 for c in cut["cuts"] if c[0] == "shot" and c[1] in RESHOT)
print(len(cut["cuts"]), "pieces;", n, "use the re-shot captures", RESHOT)
