#!/usr/bin/env bash
# Trailer v15 captures (docs/trailer_plan_v15.md): the v6-v14 rules (one Movie Maker run at a time, each quits itself,
# --audio-driver Dummy, --position 1900,600 with the user args after --, test saves, 1080p60, the game's radio bus muted).
# v15, the Developer's notes on v14:
#   - 0:07, the lobby: your pilot walking into the briefing room and sitting down (--lounge-trailer-sit, THE ROOMS lobby);
#   - 0:34, the bombers: the new formations with their sticks of bombs (bombing.gd, tools/blender/bombers.py);
#   - 0:50-0:57, the army's rockets and guns and the fleet's barrage: the new heavy shells, impacts and firing sounds
#     (shell_impact.gd, bombardment.gd, allies.gd, explosion_audio.gd);
#   - 1:00, the MBT's commander: the tank crew v2;
#   - 1:34, the line: a take with no TSF through a Destroyer-class.
#   bash tools/trailer/shots_v15.sh <out_dir> [shot ...]        (no shots: all of them)
# Run a copy (bash reads the script as it goes); TRAILER_HERE=<repo> for a copy run from elsewhere.
here="${TRAILER_HERE:-$(cd "$(dirname "$0")/../.." && pwd)}"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture_v4.sh" "$out" "$@"; }
SM="--trsmooth=0.3"
FLEET="res://scenes/carrier/bombardment.tscn"
BOMB4="--mission=hunt_laser --sortie-roll=zone:kitayama,start:pad,front:quiet,push:valley1,find:exact,arty:none,kill:assault,exit:bomb,extra:none,rtb:home --sortie-seed=5 --beat=exit_bomb --lasers-down --bomb-eta=8 --auto=story --invuln --tough --chase --frontcam --nohud --nocomms --nospeedfx --flightplan=map --weather=overcast"
sel lobbysit   && TRAILER_BARE=1 cap lobbysit 16 --lobby=rooms --lounge-test-trailersit="$out/lobbysit_png"
sel stream4    && cap stream4 26 $BOMB4 --frontcam-at=700,45 --streamcam=8-26
sel carpet     && cap carpet 32 $BOMB4 --frontcam-at=700,45
sel fleet      && TRAILER_SCENE=$FLEET cap fleet 25 --bship-cam=director
sel fleetshore && TRAILER_SCENE=$FLEET cap fleetshore 20 --bship-cam=shore
sel fleetbar   && TRAILER_SCENE=$FLEET cap fleetbar 14 --bship-cam=barrels
sel allymlrs   && TRAILER_BARE=1 cap allymlrs 32 --allies-test --allycam=mlrs
sel allyhow    && TRAILER_BARE=1 cap allyhow 32 --allies-test --allycam=howitzer
sel allygal    && TRAILER_BARE=1 cap allygal 36 --allies-test --allycam=gallery
sel lineshld   && cap lineshld 16 --debug-scene=tr6_line --trcam=2:shoulder:14 $SM
sel linelow    && cap linelow 16 --debug-scene=tr6_line --trcam=me:low:30 --trlook=0,0,0 $SM
echo ALL DONE
