#!/usr/bin/env bash
# Loading screen art, step 1: photograph one or more scenes of tools/loading_art/scenes.json in the game (shoot.gd).
#   bash tools/loading_art/shoot.sh <out_dir> <scene id>[:shot,shot] ...
# One small window at a time (it needs the GPU), no sound, test saves, each run quits itself. Then filter.py.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
source "$here/tools/godot_path.sh"
out="$1"; shift
mkdir -p "$out"
for s in "$@"; do
	id="${s%%:*}"; shots=""; [ "$s" != "$id" ] && shots="--la-shots=${s#*:}"
	extra=$(python -c "
import json,sys
for p in json.load(open(sys.argv[1],encoding='utf-8'))['presets']:
    if p['id']==sys.argv[2]: print('\n'.join(p.get('args',['--debug-scene='+p['id'],'--chase','--livery=IMPERIAL WHITE','--pintle=empty'])))" "$here/tools/loading_art/scenes.json" "$id" | tr -d '\r')
	mapfile -t EX <<< "$extra"
	timeout 480 "$G" --path "$here" res://tools/loading_art/shoot.tscn --resolution 640x360 --position 1900,600 --audio-driver Dummy \
		--log-file "$out/$id.log" -- --auto=stand --gen-wing --no-zero --notag --nohud --nocomms --mute-radio --invuln --loadscreen=off \
		--quality=native --gfx=fps:off --test-head=doge --test-callsign=DOGE --test-look=body:male,voice:hero,name:DOGE \
		--debug-scenes-file=res://tools/loading_art/scenes.json --la-scene="$id" --la-out="$out" $shots "${EX[@]}" < /dev/null > /dev/null 2>&1
	echo "$id exit $?"; grep -E "LOADING ART|SCRIPT ERROR|Parse Error" "$out/$id.log" | head -12
done
