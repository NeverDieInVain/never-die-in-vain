"""Builds tools/trailer/cut_v17.json from cut_v16.json (docs/trailer_plan_v17.md): the Developer on v16, "at 17 seconds a
mech is sliding across the floor with no walk anim". The cause: --basecam (scripts/hangar_base.gd's test cameras) places
the camera after the machines pose for the frame, so their animation LOD judged them from main.gd's chase camera (on the
pad, looking away), saw them off screen and froze their gait: a capture artefact, not the game (in play the camera is
placed before they pose). Fixed in the capture: --basecam turns the animation LOD off. hgtour and hgdoor re-captured
(shots_v16.sh: same names, commands and in-points), checked frame by frame: the legs step in time with the walk.
Run from the repo root: python tools/trailer/build_cut_v17.py [--fortmix v11]"""
import json
import sys

R = "tools/trailer/"
args = sys.argv[1:]
fort = "--fortmix" in args and args[args.index("--fortmix") + 1] == "v11"
cut = json.load(open(R + ("cut_v16_fortv11.json" if fort else "cut_v16.json"), encoding="utf8"))
cut["_doc"] = ("Trailer v17 cut (docs/trailer_plan_v17.md): v16's piece for piece; Hangar Four's two shots re-captured with the "
               "machines' gait running (the --basecam animation-LOD fix); the Fort-class death's music %s." % (
                   "faded out (v11's: the alternate)" if fort else "faded to -7 dB"))
cut.pop("v16", None)
cut["v17"] = ["hgtour", "hgdoor"]
out = R + ("cut_v17_fortv11.json" if fort else "cut_v17.json")
json.dump(cut, open(out, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(cut["cuts"]), "pieces ->", out)
