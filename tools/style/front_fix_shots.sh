#!/usr/bin/env bash
# THE FRONT, the Developer's fixes (wrecked telegraph line, burnt-out trees, fine ash): the comparison
# grabs, the same fixed cameras each run.
#   bash tools/style/front_fix_shots.sh <out_dir> [extra game args...]
# (before: --front-poles=off --front-trees=off, and the old ash shader)
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; shift 1
S="$here/tools/style/front_shots.sh"
bash "$S" "$out/road_low" fl_still 3 front_on --shot-cam=392,1880,7,270,1350,3 "$@"
bash "$S" "$out/road_30" fl_still 3 front_on --shot-cam=360,1800,30,290,1350,0 "$@"
bash "$S" "$out/hover" fl_hover 3,5 front_on "$@"
bash "$S" "$out/trees_30" fl_still 3 front_on --shot-cam=-2600,100,30,-2700,-300,0 "$@"
bash "$S" "$out/trees_close" fl_still 3 front_on --shot-cam=-2640,-110,5,-2700,-220,4 "$@"
