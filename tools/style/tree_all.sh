#!/usr/bin/env bash
# TREES (graphics): every comparison scene (tools/style/tree_scenes.json), CLASSIC vs PAINTERLY trees on
# GROUND PAINTERLY, then the sheets: bash tools/style/tree_all.sh <out_dir> [extra game args...]
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; shift
for s in t_noe t_edge t_hover t_high; do
	bash "$here/tools/style/tree_shots.sh" "$out/$s" "$s" 4 --ground=painterly "$@"
done
python "$here/tools/style/tree_sheet.py" "$out"
