#!/usr/bin/env bash
# THE FRONT: in-game grabs at 1080p native, MSAA 2X, every PAINTERLY layer on, GRASS off.
#   bash tools/style/front_shots.sh <out_dir> <scene_id> <times,...> <cfgs> [extra game args...]
# cfgs (MissionStyle --mstyle-cmp): front_on (as built), front_off+front_on (the band and its war
# items off / on live; the farms keep yielding), or a single cfg with --front-band=off in the extra
# args (no front at all: the real "before"). -> <out_dir>/mstyle_<T>_<cfg>.png.
# Scenes: tools/style/front_scenes.json (fl_*; fixed views: fl_still + --shot-cam=x,z,h,tx,tz,th).
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; scene="$2"; times="$3"; cfgs="$4"; shift 4
last="${times##*,}"
secs=$(python -c "print(int(float('$last')) + 6)")
mkdir -p "$out"
TRAILER_NATIVE=1 bash "$here/tools/trailer/capture.sh" "$out" "run_$scene" "$secs" \
	--debug-scenes-file=res://tools/style/front_scenes.json --debug-scene="$scene" \
	--gfx=aa:msaa2,res:native,grass:off --ground=painterly --skystyle=painterly --trees-style=painterly --props-style=painterly \
	--mstyle-cmp="$out:$times:$cfgs" "$@"
grep -n "SHADER ERROR\|SCRIPT ERROR\|FRONT BAND\|GROUND DETAIL front" "$out/run_$scene.log" | head -8
