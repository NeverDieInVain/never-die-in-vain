#!/usr/bin/env bash
# GROUND (graphics layer 1): same-camera CLASSIC vs PAINTERLY grabs at 1080p native, MSAA 2X.
#   bash tools/style/ground_shots.sh <out_dir> <scene_id> <times,...> [extra game args...]
# Each time T (s from the start) the game pauses and grabs the whole screen with GROUND CLASSIC and
# then PAINTERLY: <out_dir>/mstyle_<T>_ground_classic.png / _ground_painterly.png (MissionStyle --mstyle-cmp).
# Scenes: tools/style/ground_scenes.json. Sheets: python tools/style/ground_sheets.py.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; scene="$2"; times="$3"; shift 3
last="${times##*,}"
secs=$(python -c "print(int(float('$last')) + 6)")
mkdir -p "$out"
TRAILER_NATIVE=1 bash "$here/tools/trailer/capture.sh" "$out" "run_$scene" "$secs" \
	--debug-scenes-file=res://tools/style/ground_scenes.json --debug-scene="$scene" \
	--gfx=aa:msaa2,res:native --mstyle-cmp="$out:$times:ground_classic+ground_painterly" "$@"
grep -n "SHADER ERROR" "$out/run_$scene.log" | head -5
