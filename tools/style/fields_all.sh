#!/usr/bin/env bash
# FARM FIELDS: every comparison grab for the sheets (fields off | on, 1080p MSAA 2X, every PAINTERLY layer,
# GRASS off), then the sheets: bash tools/style/fields_all.sh [out_dir]   (default builds/trailer/fields)
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="${1:-$here/builds/trailer/fields}"
out="$(cygpath -m "$out" 2>/dev/null || echo "$out")"  # (Godot wants C:/..., not /c/...)
raw="$out/raw"
cd "$here"
shot() {  # name scene times [args...]
	local name="$1" scene="$2" times="$3"
	shift 3
	bash tools/style/fields_shots.sh "$raw" "$name" "$scene" "$times" "$@" | grep -v "^[0-9]*:DEBUG\|FARM"
}
shot high_district f_district 7 --zonecam=1600,750,1900,-300,0,-1000,2
shot high_wild f_wild 7 --zonecam=1500,700,1800,-300,0,-1000,2
shot top_district f_district 7 --zonecam=0,1500,40,0,0,0,2
shot noe f_noe 6,9 --zonecam=0,28,-70,0,0,300,2
shot noe_chase f_noe 7
shot farmstead f_farmstead 7 --zonecam=60,35,120,-60,0,-80,2
shot items f_items 7 --zonecam=10,9,-50,-40,0,-95,2
shot flyover f_noe 6,12 --debug-scenes-file=res://data/debug_scenes.json --debug-scene=terrain_flyover
python tools/style/fields_sheets.py "$out"
