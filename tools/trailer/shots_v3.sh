#!/usr/bin/env bash
# Trailer v3 captures: one Movie Maker run at a time (each quits itself, no sound out, test saves).
# The Developer's rule for v3: your own TSF is only ever seen from the cockpit. The exterior shots film
# the AI wing (--trcam=<slot>:<mode>, main.gd _trailer_cam: your machine is hidden while it runs).
#   bash tools/trailer/shots_v3.sh <out_dir> [shot ...]
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture.sh" "$out" "$@"; }
LJ="--mission=hunt_laser --sortie-roll=zone:kitayama,start:pad,front:quiet,push:valley1,find:exact,arty:none,kill:assault,exit:bomb,extra:none,rtb:home --sortie-seed=5"
CW="--mission=captain_wing --sortie-roll=zone:kitayama,start:patrol,main:charge,comp:none,extra:none,rtb:home --sortie-seed=3"
STORY="--auto=story --invuln --tough"
# 02 alone in a scene: recruit 0 takes slot 02, so PEPE first (and the strongest screamer, chosuke).
PEPE02="PEPE:male:chosuke,APU:male,KESTREL:female"

sel brief     && cap brief 40 --briefing-test=captain_wing:"$out/brief_png"
sel hands     && cap hands 11 --debug-scene=tr3_hands --cklook=0,-24 --realkeys=4@0.8,3@1.9,Y@3.0,W@3.8+3,LMB@4.6+3.6,4@8.9
sel leapside  && cap leapside 9 --debug-scene=tr3_leap --trcam=2:side:48
sel leaporbit && cap leaporbit 12 --debug-scene=tr3_leap --trcam=2:orbit:36:8
sel dlow      && cap dlow 14 --debug-scene=tr3_destroyer --trcam=2:low
sel dside     && cap dside 14 --debug-scene=tr3_destroyer --trcam=2:side:70
sel eaten     && TRAILER_CAST=$PEPE02 cap eaten 14 --debug-scene=tr3_eaten --cklook=0,-6
sel crush     && cap crush 11 --debug-scene=tr3_crush --cklook=0,-4
sel lasered   && cap lasered 14 --debug-scene=ff_lasers $STORY --trcam=1:chase:46:16
sel captchase && cap captchase 16 $CW --beat=main_ch_race $STORY --trcam=11:chase
sel captfly   && cap captfly 16 $CW --beat=main_ch_race $STORY --trcam=11:flyby:320:40
sel ljchase   && cap ljchase 16 --debug-scene=lj_nest $STORY --trcam=1:chase
sel ljlow     && cap ljlow 16 --debug-scene=lj_nest $STORY --trcam=3:low
sel lineflyby && cap lineflyby 16 --debug-scene=lj_line_engaged $STORY --trcam=2:flyby:300:30
sel bombs     && cap bombs 30 $LJ --beat=exit_bomb --lasers-down --bomb-eta=8 $STORY --trcam=2:low
sel convoy    && cap convoy 16 --debug-scene=refugee_last_convoy $STORY --trcam=1:chase:50:18
sel noechase  && cap noechase 14 --debug-scene=tr3_noe --trcam=2:chase:34:9
sel noeside   && cap noeside 14 --debug-scene=tr3_noe --trcam=1:side:38
sel noefp     && cap noefp 14 --debug-scene=tr3_noe --cklook=0,-14
sel captback  && cap captback 16 $CW --beat=main_ch_behind $STORY --trcam=11:chase:40:12
sel captside  && cap captside 16 $CW --beat=main_ch_behind $STORY --trcam=11:side:45
echo ALL DONE
