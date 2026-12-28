#!/usr/bin/env bash
# The mission board's pictures, step 1: photograph scenes of tools/mission_art/scenes.json in the game (tools/loading_art/shoot.gd).
#   bash tools/mission_art/shoot.sh <out_dir> <scene id>[:shot,shot] ...
# One small window at a time (it needs the GPU), no sound, test saves, each run quits itself.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
source "$here/tools/godot_path.sh"
file="res://tools/mission_art/scenes.json"; out="$1"; shift
mkdir -p "$out"
for s in "$@"; do
	id="${s%%:*}"; shots=""; [ "$s" != "$id" ] && shots="--la-shots=${s#*:}"
	timeout 300 "$G" --path "$here" res://tools/loading_art/shoot.tscn --resolution 640x360 --position 1900,600 --audio-driver Dummy \
		--log-file "$out/$id.log" -- --auto=stand --gen-wing --no-zero --notag --nohud --nocomms --mute-radio --invuln --loadscreen=off \
		--quality=native --gfx=fps:off --test-head=doge --test-callsign=DOGE --test-look=body:male,voice:hero,name:DOGE \
		--debug-scenes-file="$file" --la-file="$file" --la-scene="$id" --debug-scene="$id" --la-out="$out" $shots \
		--chase "--livery=IMPERIAL WHITE" --pintle=empty < /dev/null > /dev/null 2>&1
	echo "$id exit $?"; grep -E "LOADING ART|SCRIPT ERROR|Parse Error" "$out/$id.log" | head -14
done
