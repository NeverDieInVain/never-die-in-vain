#!/usr/bin/env bash
# FARM FIELDS (GROUND PAINTERLY): same-camera grabs with the fields off and on, 1080p native, MSAA 2X, every
# PAINTERLY layer on, GRASS off.
#   bash tools/style/fields_shots.sh <out_dir> <tag> <scene_id> <times,...> [extra game args, e.g. --zonecam=...]
# Each time T the game pauses and grabs the screen with FARM FIELDS off, then on:
# <out_dir>/<tag>/mstyle_<T>_fields_off.png / _fields_on.png. Scenes: tools/style/fields_scenes.json (or
# --debug-scenes-file=... --debug-scene=... in the extra args for another file's scene).
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1/$2"; scene="$3"; times="$4"; shift 4
last="${times##*,}"
secs=$(python -c "print(int(float('$last')) + 8)")
mkdir -p "$out"
TRAILER_NATIVE=1 bash "$here/tools/trailer/capture.sh" "$out" "run" "$secs" \
	--debug-scenes-file=res://tools/style/fields_scenes.json --debug-scene="$scene" \
	--gfx=aa:msaa2,res:native,grass:off --ground=painterly --skystyle=painterly --trees-style=painterly --props-style=painterly \
	--mstyle-cmp="$out:$times:fields_off+fields_on" "$@"
grep -n "SHADER ERROR\|SCRIPT ERROR\|Parse Error\|FARM" "$out/run.log" | head -8
