#!/usr/bin/env bash
# THE FRONT: the world view's GPU time and the frame time, front off / on, live (no Movie Maker: its
# frame grabs skew the timings), 1080p native, MSAA 2X (SHARP's), every PAINTERLY layer on, GRASS off,
# the configs swapped every 4 s round and round (GPU clocks drift: alternate, repeat).
#   bash tools/style/front_bench.sh <out_dir> <scene_id> <secs> [cfgs] [extra game args...]
# cfgs: front_off,front_on (default; MissionStyle --mstyle-bench: the band's shader and the war items
# live). Scenes: tools/style/front_scenes.json (fl_*).
# -> <out_dir>/bench_<scene>.log with "MSBENCH <cfg> gpu <ms> frame <ms> (<n> frames)" lines.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
G="$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"
out="$1"; scene="$2"; secs="$3"; cfgs="${4:-front_off,front_on}"; shift 4 2>/dev/null || shift 3
mkdir -p "$out"
ovr=""
if [ ! -e "$here/override.cfg" ]; then
	ovr="$here/override.cfg"
	printf '[display]\n\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\n' > "$ovr"
fi
log="$out/bench_${scene}.log"
timeout $(( secs + 150 )) "$G" --path "$here" --audio-driver Dummy --resolution 1920x1080 --position 40,40 \
	-- --gen-wing --no-zero --subs=en --notag --pilot-seed=777 --tsf=v2 \
	--debug-scenes-file=res://tools/style/front_scenes.json --debug-scene="$scene" \
	--gfx=aa:msaa2,res:native,vsync:off,fps_cap:0,grass:off --ground=painterly --skystyle=painterly --trees-style=painterly --props-style=painterly \
	--mstyle-bench=4:$cfgs --quit="$secs" "$@" \
	< /dev/null > "$log" 2>&1
rc=$?
[ -n "$ovr" ] && rm -f "$ovr"
grep "MSBENCH\|SHADER ERROR\|SCRIPT ERROR" "$log"
echo "exit $rc"
