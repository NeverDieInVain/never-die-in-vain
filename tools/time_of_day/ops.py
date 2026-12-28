"""The test missions of tools/time_of_day/test.sh: ops.py OUTDIR. An empty map, a herd coming at the flight; <zone>_<time>_<weather>.json."""
import json, os, sys

WHERE = {  # zone: base, start, face (0 north, 90 east), herd ahead (m)
    "coast": ("open_coast", [-3100, -3700], 0, 420), "kunihara": ("open_kunihara", [150, 2500], 0, 420),
    "seawall": ("open_seawall", [620, -8150], 0, 420), "dustbowl": ("open_dustbowl", [-400, 9200], 0, 420),
    "kitayama": ("open_kitayama", [-250, 3900], 0, 420), "ashfall": ("ashfall_city", [0, 3000], 0, 420),
    "hive_naval": ("open_hive_naval", [0, 6800], 0, 420), "sado": ("sado_island", [-35, 3350], 0, 420)}


def op(zone, time="", weather="", herd=300):
    base, at, face, d = WHERE[zone]
    ch = {"place": {"add": {"line": {"kind": "start", "at": at, "face": face}}}}
    if herd:
        ch["place"]["add"]["herd"] = {"kind": "herd", "at": [at[0], at[1] - d], "count": herd, "mix": "mixed", "orders": "hold"}
    if time:
        ch["time_of_day"] = time
    if weather:
        ch["weather"] = weather
    return {"format": "ndiv.variant.1", "title": "TIME OF DAY TEST", "base": base, "zone": zone, "grade": "B", "seed": 1, "changes": ch}


if __name__ == "__main__":
    os.makedirs(sys.argv[1], exist_ok=True)
    for z in WHERE:
        for t in ["", "dawn", "day", "dusk", "night"]:
            for w in ["", "clear", "overcast", "rain", "storm", "fog", "dusk", "dusk_rain"]:
                with open(os.path.join(sys.argv[1], "%s_%s_%s.json" % (z, t or "own", w or "own")), "w") as f:
                    json.dump(op(z, t, w), f)
