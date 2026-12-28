#!/usr/bin/env bash
# FARM FIELDS (GROUND PAINTERLY): the world view's GPU time, fields off vs on (every PAINTERLY layer on, GRASS off), live (no Movie Maker:
# its frame grabs skew the timings), 1080p native, MSAA 2X, the configs swapped every 4 s.
#   bash tools/style/fields_bench.sh <out_dir> <scene_id> <secs> [extra game args...]
# -> <out_dir>/bench_<scene>.log with "MSBENCH fields_off gpu <ms> frame <ms> (<n> frames)" lines.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
source "$here/tools/godot_path.sh"
out="$1"; scene="$2"; secs="$3"; shift 3
mkdir -p "$out"
ovr=""
if [ ! -e "$here/override.cfg" ]; then
	ovr="$here/override.cfg"
	printf '[display]\n\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\n' > "$ovr"
fi
timeout $(( secs + 120 )) "$G" --path "$here" --resolution 1920x1080 --position 40,40 \
	-- --gen-wing --no-zero --subs=en --notag --pilot-seed=777 --tsf=v2 \
	--debug-scenes-file=res://tools/style/fields_scenes.json --debug-scene="$scene" \
	--gfx=aa:msaa2,res:native,vsync:off,fps_cap:0,grass:off --ground=painterly --skystyle=painterly --trees-style=painterly --props-style=painterly --mstyle-bench=4:fields_off,fields_on --quit="$secs" "$@" \
	< /dev/null > "$out/bench_$scene.log" 2>&1
rc=$?
[ -n "$ovr" ] && rm -f "$ovr"
grep "MSBENCH\|SHADER ERROR" "$out/bench_$scene.log"
echo "exit $rc"
