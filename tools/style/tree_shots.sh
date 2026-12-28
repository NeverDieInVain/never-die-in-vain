#!/usr/bin/env bash
# TREES (graphics): same-camera CLASSIC vs PAINTERLY tree grabs at 1080p native, MSAA 2X.
#   bash tools/style/tree_shots.sh <out_dir> <scene_id> <times,...> [extra game args...]
# Each time T (s from the start) the game pauses and grabs the whole screen with TREES CLASSIC and then
# PAINTERLY: <out_dir>/mstyle_<T>_trees_classic.png / _trees_painterly.png (MissionStyle --mstyle-cmp).
# Scenes: tools/style/tree_scenes.json (Kitayama's forest band west of the airfield). GROUND as the
# extra args say (default: the saved test settings'; the sheets use --ground=painterly).
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; scene="$2"; times="$3"; shift 3
last="${times##*,}"
secs=$(python -c "print(int(float('$last')) + 6)")
mkdir -p "$out"
TRAILER_NATIVE=1 bash "$here/tools/trailer/capture.sh" "$out" "run_$scene" "$secs" \
	--debug-scenes-file=res://tools/style/tree_scenes.json --debug-scene="$scene" \
	--gfx=aa:msaa2,res:native,trees:far --mstyle-cmp="$out:$times:trees_classic+trees_painterly" "$@"
grep -n "SHADER ERROR\|SCRIPT ERROR" "$out/run_$scene.log" | head -5
