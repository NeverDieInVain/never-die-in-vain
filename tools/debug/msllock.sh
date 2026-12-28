#!/usr/bin/env bash
# The missile lock's reach (MissileLock, MissileSeek), headless and muted: the example mod's MSL RACK x4 with a 3 km lock on
# BETA still in their formation, dormant ones, a Heavy Laser-class and a Fort-class (tools/debug/msllock_scenes.json).
#   tools/debug/msllock.sh [scene ...]        default: every scene
#   EXTRA="--lock-near" tools/debug/msllock.sh ...   as in 0.7.11 (only the broken-off BETA lock): the A/B
# A PASS line a scene: a lock was made on what the scene holds, and a missile's burst hurt it.
cd "$(dirname "$0")/../.." || exit 1
P="${PROJ:-.}"  # (another copy of the project, its scripts apart: other sessions' half-done edits)
source tools/godot_path.sh
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
cp -r mods_example/example_equipment "$D/"
python - "$(cygpath -m "$D")/example_equipment/data/equipment/racks/msl_rack4.json" <<'P'
import json, sys
d = json.load(open(sys.argv[1])); d["missiles"] = 12
d["projectile"].update(lock_range=3000, fuel=16.0)
json.dump(d, open(sys.argv[1], "w"))
P
[ $# -gt 0 ] || set -- msllock_800 msllock_2900 msllock_heavy msllock_fort msllock_mix msllock_tiers msllock_dormant msllock_march
bad=0
for id in "$@"; do
	out=$(timeout 420 "$G" --headless --audio-driver Dummy --path "$P" -- "--debug-scenes-file=$(cygpath -m "$PWD")/tools/debug/msllock_scenes.json" \
		--debug-scene="$id" --mods-dir="$(cygpath -m "$D")" --mods=example_equipment --rack=msl_rack4 --mllog --pjlog --quit=42 $EXTRA 2>&1)
	grep -E '^(ML (LOCK|SEEK|RELEASE)|PJ (LAUNCH|TARGET|HIT|HULL|BURST))|SCRIPT ERROR|Parse Error' <<< "$out" | sed 's/^/  /'
	locks=$(grep -c '^ML LOCK' <<< "$out")
	hurt=$(grep '^PJ BURST' <<< "$out" | grep -oE '[0-9]: [^|]* -> .*$' | awk -F' -> ' '{a=$1; sub(/^[0-9]: /,"",a); if (a!=$2 && a!="dead or gone") n++} END {print n+0}')
	errs=$(grep -cE 'SCRIPT ERROR|Parse Error' <<< "$out")
	if [ "$locks" -gt 0 ] && [ "$hurt" -gt 0 ] && [ "$errs" = 0 ]; then r=PASS; else r=FAIL; bad=1; fi
	echo "MSLLOCK $id $r: $locks locks, $hurt bursts that hurt their target, errors $errs"
done
exit $bad
