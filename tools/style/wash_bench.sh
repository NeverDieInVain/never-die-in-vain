#!/usr/bin/env bash
# GROUND WASH: the world view's GPU time and the frame time, the wash off vs on (every PAINTERLY layer on, GRASS
# off), live (no Movie Maker), 1080p native, MSAA 2X, the configs swapped every 4 s.
#   bash tools/style/wash_bench.sh <out_dir> <scene_id> <secs> [cfgs, default gwash_off,gwash_on] [extra game args]
# -> <out_dir>/bench_<scene>.log with "MSBENCH <cfg> gpu <ms> frame <ms> (<n> frames)" lines. Scenes: wb_hover,
# wb_hover_chase (held at 3 m), w_noe, w_noe_chase (tools/style/wash_scenes.json). --washlog adds the CPU cost.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
source "$here/tools/godot_path.sh"
out="$1"; scene="$2"; secs="$3"; cfgs="${4:-gwash_off,gwash_on}"; shift 3; [ $# -gt 0 ] && shift
mkdir -p "$out"
ovr=""
if [ ! -e "$here/override.cfg" ]; then
	ovr="$here/override.cfg"
	printf '[display]\n\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\n' > "$ovr"
fi
timeout $(( secs + 120 )) "$G" --audio-driver Dummy --path "$here" --resolution 1920x1080 --position 40,40 \
	-- --gen-wing --no-zero --subs=en --notag --pilot-seed=777 --tsf=v2 \
	--debug-scenes-file=res://tools/style/wash_scenes.json --debug-scene="$scene" \
	--gfx=aa:msaa2,res:native,vsync:off,fps_cap:0,grass:off --ground=painterly --skystyle=painterly --trees-style=painterly --props-style=painterly \
	--mstyle-bench=4:$cfgs --quit="$secs" "$@" < /dev/null > "$out/bench_$scene.log" 2>&1
rc=$?
[ -n "$ovr" ] && rm -f "$ovr"
grep -a "MSBENCH\|SHADER ERROR\|SCRIPT ERROR" "$out/bench_$scene.log"
echo "exit $rc"
