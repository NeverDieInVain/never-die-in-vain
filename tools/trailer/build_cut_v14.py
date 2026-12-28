"""Builds tools/trailer/cut_v14.json from cut_v13.json (docs/trailer_plan_v14.md), the Developer's notes on v13:
1. no scream ("both screams are useless, so just leave them out"): no cry, no subtitle on the drop, the drop on the
   music alone; the dip under it, the comms screen's faces and Kurenai's "Here they come!" back as v11 had them;
2. the end title's art raised over a black strip so the fan-game lines no longer cover the lowest face (art_dy);
3. Minato's ships (the new Blender ship) and the Heavy Laser-class's beam (now the Laser-class's red, heavier):
   minhl3, minquay, mincrowd2, ddtown re-shot (shots_v14.sh), found first in the v14 captures folder.
Run from the repo root: python tools/trailer/build_cut_v14.py [--fortmix v11]"""
import json
import sys

R = "tools/trailer/"
args = sys.argv[1:]
fort = "--fortmix" in args and args[args.index("--fortmix") + 1] == "v11"
base = json.load(open(R + ("cut_v13_fortv11.json" if fort else "cut_v13.json"), encoding="utf8"))
v11 = json.load(open(R + "cut_v11.json", encoding="utf8"))
cuts = [list(c) for c in base["cuts"]]

# 1. no scream: v11's radio line for Kurenai, no cry; v11's subtitles and dips; v11's comms screen
radio = [dict(r) for r in base["radio"] if "scream" not in r["file"]]
ku11 = next(r for r in v11["radio"] if r["file"].endswith("st_cw_ku_intercept.wav"))
for r in radio:
    if r["file"].endswith("st_cw_ku_intercept.wav"):
        r["at"] = ku11["at"]
subs = [list(s) for s in v11["subs"]]
duck = list(v11.get("duck", []))
por = next(c for c in cuts if c[0] == "portraits")
por11 = next(c for c in v11["cuts"] if c[0] == "portraits")
por[2] = dict(por[2], faces=[list(f) for f in por11[2]["faces"]])

# 2. the end title: the art raised 100 px, the legal lines on the black under the cast
ts = next(c for c in cuts if c[0] == "titleseq")
ts[2] = dict(ts[2], art_dy=100)

cut = dict(base)
cut["_doc"] = ("Trailer v14 cut (docs/trailer_plan_v14.md): v13's, with no scream on the drop (v11's radio, dips and comms screen), "
               "the end title's art raised clear of the fan-game lines, Minato's new ships and the Heavy Laser-class's red beam "
               "re-shot; the Fort-class death's music %s." % ("faded out (v11's: the alternate)" if fort else "faded to -7 dB"))
cut.pop("v13", None)
cut["v14"] = ["minhl3", "minquay", "mincrowd2", "ddtown"]
cut["radio"], cut["subs"], cut["duck"], cut["cuts"] = radio, subs, duck, cuts
out = R + ("cut_v14_fortv11.json" if fort else "cut_v14.json")
json.dump(cut, open(out, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(cuts), "pieces; radio fg:", [r["file"].split("/")[-1] for r in radio if r.get("fg")], "->", out)
