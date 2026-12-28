#!/usr/bin/env bash
# THE FRONT: every comparison grab (in-game, 1080p native, MSAA 2X, every PAINTERLY layer, GRASS off).
#   bash tools/style/front_all.sh <out_dir> [before]
# "before": with --front-band=off (no band, no war items, the farms where they were). Then
#   python tools/style/front_sheets.py <after_dir> <before_dir> <sheet_dir>
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"
extra=""
[ "${2:-}" = "before" ] && extra="--front-band=off"
S="$here/tools/style/front_shots.sh"
bash "$S" "$out/noe" fl_noe 4.5,6.5 front_on $extra
bash "$S" "$out/chase" fl_noe_chase 4.5,6.5 front_on $extra
bash "$S" "$out/hover" fl_hover 3 front_on $extra
bash "$S" "$out/high" fl_still 3 front_on --shot-cam=520,2100,160,450,1250,0 $extra
bash "$S" "$out/line" fl_still 3 front_on --shot-cam=330,1760,30,300,1560,0 $extra
