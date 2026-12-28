#!/usr/bin/env bash
# A whole story mission flown by the autopilot and recorded with Movie Maker, for a video review (the Developer
# 2026-12-12: the prologue missions recorded and checked for stalls, sequence breaks, anything odd).
#   bash tools/story_movie.sh <out_dir> <name> <max game seconds> <game args...>
# Writes <out_dir>/<name>.ogv (the engine's own mix) + <name>.log, then a 720p <name>.mp4. OGV, not AVI: a
# 20-minute AVI passes the format's 4 GB limit. Test saves only (game args after --); the window never takes focus
# (Game.background_window) and the sound goes to the file, not the speakers.
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
source "$here/tools/godot_path.sh"
GW="${G%_console.exe}.exe"
[ -x "$GW" ] || GW="$G"
out="$1"; name="$2"; secs="$3"; shift 3
mkdir -p "$out"
rm -f "$out/$name.ogv" "$out/$name.log"
timeout $(( secs * 4 + 300 )) "$GW" --path "$here" --position 1900,600 --audio-driver Dummy \
	--write-movie "$out/$name.ogv" --fixed-fps 30 --quit-after $(( secs * 30 )) --log-file "$out/$name.log" \
	-- --auto=story --radiolog --subs=en --notag --gfx=fps:off --keep-audio "$@" < /dev/null > /dev/null 2>&1
echo "godot exit $?"
ffmpeg -v error -y -i "$out/$name.ogv" -vf "scale=1280:-2" -c:v libx264 -preset veryfast -crf 27 -pix_fmt yuv420p \
	-c:a aac -b:a 128k "$out/$name.mp4"
ls -la "$out/$name".* | awk '{print $5, $9}'
