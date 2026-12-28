#!/usr/bin/env bash
# Gun feel review clips (2026-10-16): one GUN RANGE debug scene on the --auto=gunfeel script, recorded with
# Godot's Movie Maker (picture and the engine's own mix), converted to a small mp4 (H.264 + AAC).
#   bash tools/gunfeel_clip.sh <out_dir> <name> <debug-scene id> [extra game args...]
# e.g. bash tools/gunfeel_clip.sh shots/gf before_cockpit gun_range_beta
#      bash tools/gunfeel_clip.sh shots/gf before_chase gun_range_beta --gf-view=chase
#      bash tools/gunfeel_clip.sh shots/gf before_120 gun_range_beta --gf-alt
# Windowed (Movie Maker needs a window): off to the side at 1900,600, quits by itself after 13.5 s.
# Test saves only (any user argument picks them).
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
GW="$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64.exe"
out="$1"; name="$2"; scene="$3"; shift 3
mkdir -p "$out"
secs="${GF_SECS:-13.5}"
frames=$(python -c "print(int(float('$secs') * 30))")
timeout 600 "$GW" --path "$here" --position 1900,600 --write-movie "$out/$name.avi" --fixed-fps 30 --quit-after "$frames" \
	-- --debug-scene="$scene" --auto=gunfeel --notag "$@" < /dev/null > "$out/$name.log" 2>&1
echo "godot exit $?"
ffmpeg -v error -y -i "$out/$name.avi" -c:v libx264 -preset slow -crf 33 -pix_fmt yuv420p -vf "scale=960:-2" \
	-c:a aac -b:a 128k "$out/$name.mp4" && rm -f "$out/$name.avi"
echo "-> $out/$name.mp4"
