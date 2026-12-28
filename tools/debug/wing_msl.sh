#!/usr/bin/env bash
# The AI wing's missiles (scripts/wing_missiles.gd), headless and muted: three F-4s of a class with the example mod's MSL RACK x4,
# the same rack as unguided rockets, or a missile gun in the hands (tools/debug/wing_msl_scenes.json).
#   tools/debug/wing_msl.sh [scene ...]        default: every scene, up to 4 at once
# A PASS line a scene: a salvo was fired and a burst seen, no script errors. "target killed": the BETA each was sent at.
cd "$(dirname "$0")/../.." || exit 1
source tools/godot_path.sh; export G
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT; export D
cp -r mods_example/example_equipment "$D/"
python - "$(cygpath -m "$D")/example_equipment/data/equipment" <<'P'
import json, sys
b = sys.argv[1]
d = json.load(open(b + "/racks/msl_rack4.json")); d.pop("lock", None); d["name"] = "RKT RACK"
p = d["projectile"]; d["projectile"] = {"kind": "explosive", "speed": 250, **{k: p[k] for k in ("radius", "damage", "falloff", "model")}}
json.dump(d, open(b + "/racks/rkt_rack4.json", "w"))
g = json.load(open(b + "/guns/t87_he.json")); g["name"] = "MSL GUN"; g["stats"].update(rate=2, mag=12)
g["projectile"] = {"kind": "missile", "speed": 250, "lock_range": 1500, "lock_cone": 12, "radius": 8, "damage": 10, "turn": 120}
json.dump(g, open(b + "/guns/msl_gun.json", "w"))
P
[ $# -gt 0 ] || set -- wmsl_rack_r wmsl_rack_p wmsl_rack_v wmsl_rack_a wmsl_lasers_a wmsl_gun_v wmsl_rocket_a
printf '%s\n' "$@" | xargs -P 4 -I{} bash -c 'timeout 200 "$G" --headless --audio-driver Dummy --fixed-fps 60 --path . -- --debug-scenes-file=tools/debug/wing_msl_scenes.json \
	--debug-scene={} --mods-dir="$(cygpath -m "$D")" --mods=example_equipment --wmslog --pjlog --wing-tally=40 --quit=60 > "$D/{}.log" 2>&1'
bad=0
for id in "$@"; do
	f="$D/$id.log"
	s=$(grep -c "^WMS .* SALVO" "$f"); b=$(grep -c "^PJ BURST" "$f"); k=$(grep "^PJ BURST" "$f" | grep -v "dead or gone -> " | grep -c -- "-> dead or gone")
	e=$(grep -cE "SCRIPT ERROR|Parse Error" "$f")
	if [ "$s" -gt 0 ] && [ "$b" -gt 0 ] && [ "$e" = 0 ]; then r=PASS; else r=FAIL; bad=1; fi
	echo "WINGMSL $id $r: $s salvos, $b bursts, target killed $k, errors $e"
done
exit $bad
