#!/usr/bin/env bash
# Trailer v2 captures: one Movie Maker run at a time (each <= 60 s, quits itself, no sound out).
# DOGE's cockpit shots look a little down (--cklook) so the new textured cockpit is in frame.
#   bash tools/trailer/shots_v2.sh <out_dir> [shot ...]
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture.sh" "$out" "$@"; }
LOOK=--cklook=0,-10
LJ="--mission=hunt_laser --sortie-roll=zone:kitayama,start:pad,front:quiet,push:valley1,find:exact,arty:none,kill:assault,exit:bomb,extra:none,rtb:home --sortie-seed=5"

sel squad    && cap squad 60 --debug-scene=firing_squad
sel bombs    && cap bombs 34 $LJ --beat=exit_bomb --lasers-down --bomb-eta=8 --auto=story --invuln --tough $LOOK
sel bombsky  && cap bombsky 34 $LJ --beat=exit_bomb --lasers-down --bomb-eta=8 --auto=story --invuln --tough --skycam
sel laser    && cap laser 8 --debug-scene=laser_exposed $LOOK
sel brawl    && cap brawl 9 --debug-scene=tr_brawl --auto=brawl $LOOK
sel charge   && cap charge 9 --debug-scene=destroyer_charge --invuln $LOOK
sel eaten    && cap eaten 13 --debug-scene=tr_pepe_eaten $LOOK
sel crush    && cap crush 12 --debug-scene=tr_crush --realkeys=K@1.0,K@1.3 $LOOK
echo ALL DONE
