#!/bin/sh
# THE HIVE DANCE: records data/cutscenes/hive_dance.json (tools/dance/gen_hive_dance.py) in a muted window with Movie Maker
# (frame by frame, so slow frames cost nothing) and makes the mp4.
#   sh tools/dance/record_hive_dance.sh [workdir]
here="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$here" || exit 1
G="${GODOT:-$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}"
work="${1:-$here/deliverables/youtube/videos/hive_dance}"
mkdir -p "$work"
raw="$work/raw.avi"
rm -f "$raw"
timeout 1200 "$G" --path "$here" --audio-driver Dummy --resolution 1920x1080 --position 1900,600 --fixed-fps 30 --write-movie "$raw" res://cutscene_viewer.tscn -- --cutscene=hive_dance --cs-movie > "$work/record.log" 2>&1
if grep -qE "SCRIPT ERROR|Parse Error" "$work/record.log"; then
	grep -E "SCRIPT ERROR|Parse Error" "$work/record.log" | sort -u | head -8
	echo "RECORD HAD ERRORS"
	exit 4
fi
ffmpeg -y -hide_banner -loglevel error -i "$raw" -c:v libx264 -crf 18 -preset slow -pix_fmt yuv420p -movflags +faststart "$work/hive_dance.mp4" || exit 5
ffmpeg -y -hide_banner -loglevel error -ss 25 -i "$work/hive_dance.mp4" -frames:v 1 "$work/thumbnail.png"
rm -f "$raw"
ls -la "$work"
echo RECORDED_OK
