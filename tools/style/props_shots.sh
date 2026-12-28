#!/usr/bin/env bash
# PROPS STYLE (graphics layer 3): same-camera CLASSIC vs PAINTERLY grabs at 1080p native, MSAA 2X.
#   bash tools/style/props_shots.sh <out_dir> <tag> <scene_id> <times,...> [extra game args, e.g. --zonecam=...]
# Each time T (s from the start) the game pauses and grabs the whole screen with PROPS STYLE CLASSIC and
# then PAINTERLY: <out_dir>/<tag>/mstyle_<T>_props_classic.png / _props_painterly.png (MissionStyle --mstyle-cmp).
# Scenes: tools/style/props_scenes.json. Sheets: python tools/style/props_sheets.py.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1/$2"; scene="$3"; times="$4"; shift 4
last="${times##*,}"
secs=$(python -c "print(int(float('$last')) + 6)")
mkdir -p "$out"
TRAILER_NATIVE=1 bash "$here/tools/trailer/capture.sh" "$out" "run" "$secs" \
	--debug-scenes-file=res://tools/style/props_scenes.json --debug-scene="$scene" \
	--gfx=aa:msaa2,res:native --mstyle-cmp="$out:$times:props_classic+props_painterly" "$@"
grep -n "SHADER ERROR\|SCRIPT ERROR\|Parse Error" "$out/run.log" | head -5
