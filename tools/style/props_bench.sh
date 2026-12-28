#!/usr/bin/env bash
# PROPS STYLE (graphics layer 3): the world view's GPU and frame time, CLASSIC vs PAINTERLY, live (no Movie
# Maker), a 1920x1080 window at the SHARP preset (2/3 res, MSAA 2X), vsync off, the configs swapped every
# 4 s, round and round (GPU clock noise: compare the alternating means, and repeat runs).
#   bash tools/style/props_bench.sh <out_dir> <scene_id> <secs> [extra game args, e.g. --bldcam=...]
# -> <out_dir>/bench_<scene>.log with "MSBENCH props_classic gpu <ms> frame <ms> (<n> frames)" lines.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
source "$here/tools/godot_path.sh"
out="$1"; scene="$2"; secs="$3"; shift 3
mkdir -p "$out"
tag="${BENCH_TAG:-$scene}"
ovr=""
if [ ! -e "$here/override.cfg" ]; then
	ovr="$here/override.cfg"
	printf '[display]\n\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\n' > "$ovr"
fi
timeout $(( secs + 120 )) "$G" --path "$here" --resolution 1920x1080 --position 40,40 --audio-driver Dummy \
	-- --gen-wing --no-zero --subs=en --notag --pilot-seed=777 --tsf=v2 --nohud \
	--debug-scenes-file=res://tools/style/props_scenes.json --debug-scene="$scene" \
	--quality=sharp --gfx=vsync:off,fps_cap:0 --mstyle-bench=4:props_classic,props_painterly --quit="$secs" "$@" \
	< /dev/null > "$out/bench_$tag.log" 2>&1
rc=$?
[ -n "$ovr" ] && rm -f "$ovr"
grep "MSBENCH\|SHADER ERROR" "$out/bench_$tag.log"
echo "exit $rc"
