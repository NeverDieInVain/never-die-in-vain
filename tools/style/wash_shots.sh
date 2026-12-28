#!/usr/bin/env bash
# GROUND WASH / SPEED FX: same-moment grabs with the wash off and on, 1080p native, MSAA 2X, every PAINTERLY
# layer on, GRASS off.
#   bash tools/style/wash_shots.sh <out_dir> <scene_id> <times,...> [cfgs, default gwash_off+gwash_on] [extra game args]
# Each time T the game pauses and grabs the screen in each config: <out_dir>/<scene>/mstyle_<T>_<cfg>.png.
# Scenes: tools/style/wash_scenes.json (w_earth / w_grass / w_river hover 3 m, then 8 m at 7 s, 15 m at 14 s;
# w_*_chase the chase view; w_noe / w_noe_chase NOE at ~700 km/h; wb_* held for benches).
# Grab at 5,12,19 for the three hover heights; a frame strip: 8,8.017,8.034,8.05 (Godot runs at a fixed 60 fps).
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
source "$here/tools/godot_path.sh"
out="$1"; scene="$2"; times="$3"; cfgs="${4:-gwash_off+gwash_on}"; shift 3; [ $# -gt 0 ] && shift
last="${times##*,}"
secs=$(python -c "print(int(float('$last')) + 2)")
mkdir -p "$out/$scene"
ovr=""
if [ ! -e "$here/override.cfg" ]; then
	ovr="$here/override.cfg"
	printf '[display]\n\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\n' > "$ovr"
fi
timeout $(( secs * 10 + 120 )) "$G" --audio-driver Dummy --path "$here" --resolution 1920x1080 --position 40,40 --fixed-fps 60 \
	-- --gen-wing --no-zero --subs=en --notag --pilot-seed=777 --tsf=v2 \
	--debug-scenes-file=res://tools/style/wash_scenes.json --debug-scene="$scene" \
	--gfx=aa:msaa2,res:native,grass:off --ground=painterly --skystyle=painterly --trees-style=painterly --props-style=painterly \
	--mstyle-cmp="$out/$scene:$times:$cfgs" --quit="$secs" "$@" < /dev/null > "$out/$scene.log" 2>&1
rc=$?
[ -n "$ovr" ] && rm -f "$ovr"
grep -a "SHADER ERROR\|SCRIPT ERROR\|MSTYLE CMP" "$out/$scene.log" | head -20
echo "exit $rc"
