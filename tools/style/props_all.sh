#!/usr/bin/env bash
# PROPS STYLE (graphics layer 3): every comparison shot, CLASSIC vs PAINTERLY, same cameras, 1080p MSAA 2X.
#   bash tools/style/props_all.sh <out_dir> [only-regex] [extra game args...]
# -> <out_dir>/<shot>/mstyle_<T>_props_classic.png / _props_painterly.png; then python tools/style/props_sheets.py <out_dir>.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; only="${2:-.}"; shift; [ $# -gt 0 ] && shift
S="$here/tools/style/props_shots.sh"
set -- --nohud "$@"
run() {  # name scene time args...
	local n="$1"; shift
	if echo "$n" | grep -qE "$only"; then bash "$S" "$out" "$n" "$@"; fi
}
run village_close p_village 8 "--bldcam=-375,-905,9,-300,-1000,5" "$@"
run village_wide p_village 8 "--bldcam=-420,-860,16,-300,-1000,4" "$@"
run village_noe p_village_noe 7 "$@"
run airfield p_airfield 8 "--bldcam=-1895,11005,6,-1985,10985,12" "$@"
run airfield_tower p_airfield 8 "--bldcam=-1615,10925,6,-1570,10860,14" "$@"
run airfield_huts p_airfield 8 "--bldcam=-1790,10860,9,-1870,10765,3" "$@"
run corridor p_corridor 8 "$@"
run shrine p_shrine 8 "--bldcam=1360,4040,6,1350,3990,5" "$@"
run bridge p_bridge 8 "--bldcam=660,5640,8,616,5533,3" "$@"
run pylons p_pylons 8 "--bldcam=2590,5320,6,2681,5364,28" "$@"
run viaduct p_still 8 "--bldcam=3650,13650,10,3865,13365,30" "$@"
