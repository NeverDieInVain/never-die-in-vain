#!/usr/bin/env bash
# QUICK SETUP's pictures of the cockpits and the HUDs (assets/ui/setup/), taken again from the game as it is now: run it when a
# cockpit or a HUD changes, look at them, then import (tools/godot_path.sh's Godot --headless --import) and commit.
#   tools/setup_shots.sh [out folder]     three short windows, 1920x1080, muted, one after another
cd "$(dirname "$0")/.." || exit 1
source tools/godot_path.sh
export SETUP_OUT="${1:-$(pwd -W 2> /dev/null || pwd)/assets/ui/setup}"
mkdir -p "$SETUP_OUT"
for s in cockpit_classic cockpit_lore hud; do
	export SETUP_SET=$s
	args="--gfx=cklayout:lore,fps:off"
	[ $s != hud ] && args="--gfx=cklayout:${s#cockpit_},fps:off,fov:82 --nohud --cklookpan=0,${SETUP_PITCH:--20},2,1"
	timeout 240 "$G" --audio-driver Dummy --path . --resolution 1920x1080 --position 1900,600 -s tools/setup_shots.gd -- \
		--debug-scenes-file=tools/setup_shots.json --debug-scene=setup_shot --settings-file=setup_shots --quality=native $args 2>&1 | grep -E 'SETUP SHOT|SCRIPT ERROR|Parse Error'
done
