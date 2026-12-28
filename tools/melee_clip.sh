#!/usr/bin/env bash
# Melee AI review clips (2026-10-18): a CQB AI debug scene recorded with Movie Maker, the camera beside the
# fight (--melee-cam, tools/melee_cam.gd: the fighters' class and tally on screen), to a small mp4.
#   bash tools/melee_clip.sh <out_dir> <scene id> [seconds] [extra game args...]
# Windowed (Movie Maker needs a window): off to the side at 1900,600, quits by itself.
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
GW="$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64.exe"
out="$1"; scene="$2"; secs="${3:-25}"; shift 2; [ $# -gt 0 ] && shift
mkdir -p "$out"
frames=$(python -c "print(int(float('$secs') * 30))")
timeout 900 "$GW" --path "$here" --position 1900,600 --write-movie "$out/$scene.avi" --fixed-fps 30 --quit-after "$frames" \
	-- --debug-scene="$scene" --melee-cam --nohud --notag --melee-stats "$@" < /dev/null > "$out/$scene.log" 2>&1
echo "godot exit $?"
ffmpeg -v error -y -i "$out/$scene.avi" -c:v libx264 -preset slow -crf 30 -pix_fmt yuv420p -vf "scale=1280:-2" \
	-c:a aac -b:a 128k "$out/$scene.mp4" && rm -f "$out/$scene.avi"
echo "-> $out/$scene.mp4"
