#!/usr/bin/env bash
# GROUND PAINTERLY's RELIEF and GROUND DETAIL: the world view's GPU time, A vs B, live (no Movie Maker:
# its frame grabs skew the timings), 1080p native, MSAA 2X (SHARP's), every PAINTERLY layer on, GRASS
# off, the configs swapped every 4 s round and round (GPU clocks drift: alternate, repeat).
#   bash tools/style/detail_bench.sh <out_dir> <scene_id> <secs> <cfgA,cfgB> [extra game args...]
# cfgs: relief_off,relief_on | gdetail_off,gdetail_on (MissionStyle --mstyle-bench). Scenes:
# tools/style/detail_scenes.json (gd_*) or data/debug_scenes.json (terrain_flyover: pass
# --debug-scenes-file=res://data/debug_scenes.json after).
# -> <out_dir>/bench_<scene>_<cfgA>.log with "MSBENCH <cfg> gpu <ms> frame <ms> (<n> frames)" lines.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
source "$here/tools/godot_path.sh"
out="$1"; scene="$2"; secs="$3"; cfgs="$4"; shift 4
mkdir -p "$out"
ovr=""
if [ ! -e "$here/override.cfg" ]; then
	ovr="$here/override.cfg"
	printf '[display]\n\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\n' > "$ovr"
fi
log="$out/bench_${scene}_${cfgs%%,*}.log"
timeout $(( secs + 120 )) "$G" --path "$here" --resolution 1920x1080 --position 40,40 \
	-- --gen-wing --no-zero --subs=en --notag --pilot-seed=777 --tsf=v2 \
	--debug-scenes-file=res://tools/style/detail_scenes.json --debug-scene="$scene" \
	--gfx=aa:msaa2,res:native,vsync:off,fps_cap:0,grass:off --ground=painterly --skystyle=painterly --trees-style=painterly --props-style=painterly \
	--mstyle-bench=4:$cfgs --quit="$secs" "$@" \
	< /dev/null > "$log" 2>&1
rc=$?
[ -n "$ovr" ] && rm -f "$ovr"
grep "MSBENCH\|SHADER ERROR\|SCRIPT ERROR" "$log"
echo "exit $rc"
