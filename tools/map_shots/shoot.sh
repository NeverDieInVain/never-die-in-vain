#!/usr/bin/env bash
# A map's views, photographed in the game (tools/loading_art/shoot.gd: a camera of its own, 2560x1440, no HUD).
#   bash tools/map_shots/shoot.sh <file in tools/map_shots, no .json> <out_dir> <scene id>[:shot,shot] ...
# SHOT_ARGS="--weather=clear": more game flags for every shot (a rolled sortie's sky, say).
# One small window at a time (it needs the GPU), no sound, test saves, each run quits itself.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
source "$here/tools/godot_path.sh"
file="res://tools/map_shots/$1.json"; out="$2"; shift 2
mkdir -p "$out"
for s in "$@"; do
	id="${s%%:*}"; shots=""; [ "$s" != "$id" ] && shots="--la-shots=${s#*:}"
	timeout 420 "$G" --path "$here" res://tools/loading_art/shoot.tscn --resolution 640x360 --position 1900,600 --audio-driver Dummy \
		--log-file "$out/$id.log" -- --auto=stand --gen-wing --no-zero --notag --nohud --nocomms --mute-radio --invuln --loadscreen=off \
		--quality=native --gfx=fps:off --test-head=doge --test-callsign=DOGE --test-look=body:male,voice:hero,name:DOGE \
		--debug-scenes-file="$file" --la-file="$file" --la-scene="$id" --debug-scene="$id" --la-out="$out" $shots \
		--chase "--livery=IMPERIAL WHITE" --pintle=empty ${SHOT_ARGS:-} < /dev/null > /dev/null 2>&1
	echo "$id exit $?"; grep -E "LOADING ART|SCRIPT ERROR|Parse Error|CITYPLAN" "$out/$id.log" | head -12
done
