#!/usr/bin/env bash
# WATER v2 in the game itself (the sea under a mission's own light, the ships, the wing): a short windowed run that
# grabs the screen at the given times and quits. Test saves only (the args below), 1920x1080 SHARP unless the extra
# args say otherwise (--gfx=res:potato,... or --gfx-preset style args).
#   bash tools/style/water_game_shots.sh <out_dir> <tag> <times,...> [extra game args: --debug-scene=coast_skim, --zonecam=...]
# -> <out_dir>/<tag>_<t>.png and <out_dir>/<tag>.log
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
G=$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe
out="$1"; tag="$2"; times="$3"; shift 3
last="${times##*,}"
secs=$(python -c "print(int(float('$last')) + 3)")
mkdir -p "$out"
timeout $(( secs * 4 + 180 )) "$G" --path "$here" --audio-driver Dummy --resolution 1920x1080 --position 1900,600 \
	-- --gen-wing --no-zero --subs=en --notag --pilot-seed=777 --tsf=v2 \
	--shots="$out/$tag.tmp" --at="$times" --quit="$secs" "$@" < /dev/null > "$out/$tag.log" 2>&1
rc=$?
for f in "$out/$tag.tmp"/*.png; do [ -e "$f" ] && mv "$f" "$out/${tag}$(basename "$f" | sed 's/^[a-z]*//')"; done
rmdir "$out/$tag.tmp" 2>/dev/null
echo "exit $rc -> $out/$tag.log"
grep -n "SHADER ERROR\|SCRIPT ERROR\|Parse Error" "$out/$tag.log" | head -8
