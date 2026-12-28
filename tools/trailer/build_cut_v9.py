"""Builds tools/trailer/cut_v9.json from cut_v8.json (docs/trailer_plan_v9.md): v8's cut, timing, mix and radio kept
piece for piece; shots swapped in place (same in / out on the grid) for v9's captures (shots_v9.sh): the new models,
the real places, the loadouts, the losses and the Fort-class death from the seat.
Run from the repo root: python tools/trailer/build_cut_v9.py"""
import json

R = "tools/trailer/"
v8 = json.load(open(R + "cut_v8.json", encoding="utf8"))
cuts = [list(c) for c in v8["cuts"]]

# index in v8's cut list (the shot list's # minus 1) -> (capture, in-point s, opts)
SWAP = {
    # --- before the drop: the new models and the real places ---
    4: ("boardpad", 3.6, {}),             # carelev -> boarding B on the pad: the kneel, the belly doors, the hoist
    6: ("minquay", 15.0, {}),             # reflot -> Minato's quay: the wing drops in, the ships alongside
    7: ("mincrowd", 6.0, {"zoom": 1.6, "zx": 0.45, "zy": 0.55}),  # refcrowd -> Minato's streets, the crowd walking down (civilians v2)
    9: ("refbus", 11.0, {}),              # refbus re-shot: the buses (vehicles v2) on Kitayama's road
    15: ("asatele", 8.5, {}),             # trtele -> long lens over Asagiri's rooftops (Royal Guard)
    16: ("kitachase", 4.4, {}),           # trdolly -> chase over Kamiyama village
    19: ("lased2", 10.1, {}),             # shtele -> the flight popping over the ceiling and lased ("Laser-class! Get down!")
    20: ("allymlrs", 17.2, {"zoom": 1.5, "zx": 0.55, "zy": 0.55, "gain": 2.0}),  # re-shot (vehicles v2)
    21: ("allyhow", 3.9, {"zoom": 1.5, "zx": 0.55, "zy": 0.6, "gain": 2.0}),     # re-shot (vehicles v2)
    24: ("kitacrane", 3.2, {}),           # zrcrane -> crane up over the Kitayama valley
    25: ("asachase", 6.0, {}),            # gdchase -> the Royal Guard over Asagiri's temple grove into the town
    26: ("allygal", 22.0, {}),            # gdunder -> an army MBT close (vehicles v2), its commander sat still in the hatch
    27: ("minhl2", 71.9, {"grade": "eq=contrast=1.45:brightness=-0.11:saturation=1.3:gamma=0.92"}),            # woods -> Minato: the Heavy Laser-class's beam sinks a ship at the quay
    29: ("ddtown", 8.8, {}),             # trcrane -> Minato: a Destroyer-class pack charging down the streets
    30: ("asashiden", 3.0, {}),           # shtele -> Shiden Flight (UN BLUE) over the Asagiri basin
    31: ("lased1", 14.0, {}),             # gdchase -> 01 lased over the ceiling: the hulk falling, burning
    # --- after the drop: the loadouts and the losses ---
    39: ("guns4fp", 2.2, {}),             # weavefp -> GUN SWEEPER from the seat: four guns
    43: ("guns4front", 8.6, {}),          # ringorbit -> GUN SWEEPER: both rifles and both pylon guns at the camera
    44: ("mixstorm", 10.8, {}),           # bntfp -> STORM VANGUARD (shield, 87-P + sword)
    47: ("ddcrush", 7.0, {}),             # ddside -> a downed TSF under a Destroyer-class charge
    52: ("mixwhip", 12.0, {}),            # swordfp -> sword and rifle
    54: ("fortimpale", 4.0, {}),          # fortlow -> the Fort-class runs a wingman through, lifts it on the barb
    58: ("guns4side", 6.0, {}),           # brzero -> GUN SWEEPER broadside
    59: ("heavy57", 7.3, {}),             # flipfront -> HEAVY SWEEPER: 57 mm into the Destroyers
    62: ("lased1", 12.7, {}),              # linelow -> lased out of the air, the hulk falling
    65: ("ejectside", 5.0, {}),          # flipside -> ejection v2: the back door, the pod
    67: ("guns4shld", 7.3, {}),           # bntfp -> GUN SWEEPER over the shoulder
    69: ("grcrush", 1.5, {}),             # brshiden -> a Grappler-class on a downed TSF
    71: ("mixheavy", 10.8, {}),           # frzshld -> HEAVY SWEEPER hopping the Destroyer-class line
    74: ("ddtownlow", 9.2, {}),          # ddfp -> Minato's streets, the Destroyers on the wing
    77: ("guns4fp", 5.2, {}),             # flipfront -> four guns from the seat
    82: ("fortimpale", 6.9, {}),          # brwhip -> the impaled TSF going up, burning on the field
    85: ("ejectfar", 7.75, {}),           # frzlow -> the pod's smoke trail rising, the abandoned machine walking on and going up
    # --- the death from the seat: the Fort-class stinger through the screen, the hard cut on the impact ---
    94: ("fortdeath2", 0.42, {"gain": 9.0, "grade": ""}),  # the barb in 3.80-3.87, the impact 3.89: the cut 3.92
}
for i, (cap, t, o) in SWAP.items():
    c = cuts[i]
    assert c[0] == "shot", (i, c)
    c[1], c[2] = cap, float(t)
    keep = {k: v for k, v in c[4].items() if k in ("flash",)}
    keep.update(o)
    c[4] = keep

cut = dict(v8)
cut["_doc"] = ("Trailer v9 cut (docs/trailer_plan_v9.md): v8's cut, beat grid, mix and radio piece for piece; shots swapped "
               "in place for v9's captures (shots_v9.sh, scenes_v9.py tr9_*): the army's vehicles v2 and civilians v2, the real "
               "places (Minato's quay, ships and streets, Kitayama's valley and Kamiyama, Asagiri's temple and town, boarding B "
               "on the pad), the loadouts firing (GUN SWEEPER's four guns, sword + rifle, STORM VANGUARD, HEAVY SWEEPER's 57 mm), "
               "the losses (lased over the ceiling, crushed by a Destroyer-class charge and a Grappler, run through by the "
               "Fort-class, an ejection, a ship sunk by the Heavy Laser-class) and the death from the seat: the Fort-class's "
               "stinger through the screen, the hard cut on the impact, the 3 s of silence, NDIV-2.")
cut.pop("v8", None)
cut["v9"] = sorted({v[0] for v in SWAP.values()})
cut["cuts"] = cuts
json.dump(cut, open(R + "cut_v9.json", "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(cuts), "pieces,", len(SWAP), "swapped")
