#!/usr/bin/env bash
# Trailer v1: every shot, one Movie Maker run at a time (each <= 60 s, quits itself, no sound out).
#   bash tools/trailer/shots_v1.sh <out_dir> [shot ...]
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; shift
cap() { bash "$here/tools/trailer/capture.sh" "$out" "$@"; }
want() { [ $# -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }

sel brief    && cap brief 34 --briefing-test=hunt_laser:"$out/brief_png"
sel lobby    && cap lobby 24 --lounge-test-lobbyshots="$out/lobby_png"
sel squad    && cap squad 60 --debug-scene=firing_squad
sel noe      && cap noe 16 --debug-scene=lj_line_engaged --auto=story --invuln --tough --chase
sel noefp    && cap noefp 14 --debug-scene=lj_line_engaged --auto=story --invuln --tough
sel brawl    && cap brawl 9 --debug-scene=tr_brawl --auto=brawl
sel pounce   && cap pounce 12 --debug-scene=tank_pounce --auto=pounce
sel charge   && cap charge 13 --debug-scene=destroyer_charge --invuln
sel gpack    && cap gpack 12 --debug-scene=grappler_pack
sel wingsd   && cap wingsd 16 --debug-scene=wing_sd_latched
sel eaten    && cap eaten 16 --debug-scene=tr_pepe_eaten
sel ff       && cap ff 22 --debug-scene=ff_kurosawa --auto=story --invuln
sel bombs    && cap bombs 55 --debug-scene=lj_nest --auto=bombwatch --invuln --tough
sel crush    && cap crush 13 --debug-scene=tr_crush --realkeys=K@1.0,K@1.3
sel wingsd2  && cap wingsd2 26 --debug-scene=wing_sd_latched --arccam=2
echo ALL DONE
