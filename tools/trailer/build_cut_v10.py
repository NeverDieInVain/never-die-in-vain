"""Builds tools/trailer/cut_v10.json from cut_v9.json (docs/trailer_plan_v10.md): v9's cut, beat grid, mix and radio kept
piece for piece, with the Developer's v9 notes:
- every shot showing the Fort-class's stinger re-shot with the authored barb (fort_v1.py authored_spike), the
  straight-up climbs re-shot with the legs' neutral hang (mech_model.gd _climb_k);
- the death held: after the stinger drives through, ~1.8 s of the cockpit death (the impact, the shake and sparks,
  the screens dying, the red emergency light, the acid) before the hard cut to black; the shot before it (weavelow)
  trimmed by the same, so the cut, the 3 s of true silence and NDIV-2 stay where they were; the music's fade moved
  earlier so it ends before the hit;
- v9's weak spots re-shot: the Minato ship hit (clear weather, closer, its haze grade dropped), the crowd (closer,
  longer lens), the pod (closer, longer lens), and a real trench line (LASERJAGD's DEFENCES: the fire trench, its
  infantry, the line's MBTs and IFVs) in place of dev_frontline's.
Run from the repo root: python tools/trailer/build_cut_v10.py"""
import json

R = "tools/trailer/"
v9 = json.load(open(R + "cut_v9.json", encoding="utf8"))
cuts = [list(c) for c in v9["cuts"]]

# index in v9's cut list (the shot list's # minus 1) -> (capture, in-point s, opts or None to keep v9's)
SWAP = {
    8: ("ljtrenchguns", 17.5, {"zoom": 1.2, "zx": 0.4, "zy": 0.85}),                  # dev_frontline's trench -> LASERJAGD's zigzag fire trench, its infantry, a gun pit
    7: ("mincrowd2", 5.0, {"zoom": 1.3, "zx": 0.4, "zy": 0.75}),  # the crowd closer, on a longer lens
    27: ("minhl3", 71.9, {}),                   # the ship hit: clear weather, closer, no haze grade
    12: ("carlift", 13.2, None),                # the lift-off re-shot (the climb's neutral hang)
    13: ("carchase", 15.6, None),               # the chase off the deck re-shot (the climb)
    35: ("weavechase", 6.0, None),              # the drop re-shot (the climbs' legs)
    78: ("weavechase", 10.4, None),             # (1:48 in v9: the TSF jetting straight up)
    54: ("fortimpale", 4.0, None),              # the stinger runs a wingman through (the authored barb)
    55: ("fortfp", 2.2, None),
    82: ("fortimpale", 6.9, None),
    83: ("fortsword2", 1.7, None),
    65: ("ejectside2", 4.9, {"zoom": 1.35, "zx": 0.05, "zy": 1.0}),               # the pod, closer
    85: ("ejectfar2", 7.5, {"zoom": 1.6, "zx": 0.5, "zy": 0.6}),               # the pod's trail and the machine going up, closer
}
DEATH_IN = 0.42    # fortdeath2's in-point (s into the capture)
DEATH_HIT = 3.89   # the screen breaking (s into the capture)
DEATH_HOLD = 1.8   # s of the cockpit death after it before the cut
CUT_AT = 121.89    # the hard cut to black (v9's, kept: the silence and the title don't move)

for i, (cap, t, o) in SWAP.items():
    c = cuts[i]
    assert c[0] == "shot", (i, c)
    c[1], c[2] = cap, float(t)
    if o is not None:
        keep = {k: v for k, v in c[4].items() if k in ("flash", "fadein", "fadeout")}
        keep.update(o)
        c[4] = keep

# the death held: weavelow (94) ends earlier, the death runs on past the impact to the same cut
death = cuts[94]
assert death[0] == "shot" and death[1] == "fortdeath2", death
death_len = (DEATH_HIT - DEATH_IN) + DEATH_HOLD
death[2] = DEATH_IN
death[3] = round(death_len, 3)
prev = cuts[93]
assert prev[0] == "shot" and prev[1] == "weavelow", prev
prev[3] = "@%.3f" % (CUT_AT - death_len)
hit_at = CUT_AT - death_len + (DEATH_HIT - DEATH_IN)

# the music: the track's fade ends before the hit (was 121.6, under the impact), the gap after it longer so NDIV-2
# comes in where it did (124.89)
mus = [dict(m) for m in v9["music"]]
assert mus[0]["src"] == "ov" and mus[1]["from"] is None
end0 = mus[0]["len"] + mus[1]["len"]
mus[0]["len"] = round(hit_at - 0.25, 3)
mus[0]["fadeout"] = 2.6
mus[1]["len"] = round(end0 - mus[0]["len"], 3)

cut = dict(v9)
cut["_doc"] = ("Trailer v10 cut (docs/trailer_plan_v10.md): v9's cut, beat grid, mix and radio piece for piece; the Fort-class's "
               "stinger re-shot with the authored barb, the climbs with the legs' neutral hang, the death from the seat held "
               "%.1f s past the impact before the hard cut (weavelow trimmed to match, the music's fade ending before the hit), "
               "the Minato ship hit in clear weather, the crowd and the pod closer, a real trench line (LASERJAGD's defences)." % DEATH_HOLD)
cut.pop("v9", None)
cut["v10"] = sorted({v[0] for v in SWAP.values()} | {"fortdeath2"})
cut["music"] = mus
cut["cuts"] = cuts
json.dump(cut, open(R + "cut_v10.json", "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(cuts), "pieces,", len(SWAP), "swapped; the death %.3f s (the hit at %.2f), weavelow to %s, music 0 len %.2f, gap %.2f" % (
    death_len, hit_at, prev[3], mus[0]["len"], mus[1]["len"]))
