#!/usr/bin/env bash
# GROUND DETAIL / RELIEF: same-camera A / B grabs at 1080p native, MSAA 2X, every PAINTERLY layer on,
# GRASS off.
#   bash tools/style/detail_shots.sh <out_dir> <scene_id> <times,...> <cfgA+cfgB> [extra game args...]
# cfgs (MissionStyle --mstyle-cmp): relief_off+relief_on (GROUND PAINTERLY's relief), gdetail_off+gdetail_on
# (GROUND DETAIL). -> <out_dir>/mstyle_<T>_<cfg>.png. Scenes: tools/style/detail_scenes.json.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; scene="$2"; times="$3"; cfgs="$4"; shift 4
last="${times##*,}"
secs=$(python -c "print(int(float('$last')) + 6)")
mkdir -p "$out"
TRAILER_NATIVE=1 bash "$here/tools/trailer/capture.sh" "$out" "run_$scene" "$secs" \
	--debug-scenes-file=res://tools/style/detail_scenes.json --debug-scene="$scene" \
	--gfx=aa:msaa2,res:native,grass:off --ground=painterly --skystyle=painterly --trees-style=painterly --props-style=painterly \
	--mstyle-cmp="$out:$times:$cfgs" "$@"
grep -n "SHADER ERROR\|SCRIPT ERROR" "$out/run_$scene.log" | head -5
