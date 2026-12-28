#!/usr/bin/env bash
# Trailer v4 captures (docs/trailer_plan_v4.md): one Movie Maker run at a time (each quits itself, no
# sound out, test saves), 1080p60, the k89 Kagerou, the current kit (AC Type 87 + the issued pylons).
# The Developer's rule (v3): your own TSF is only ever seen from the cockpit; the exterior shots film the
# AI wing or a BETA (--trcam=<slot|kind>:<mode>, main.gd _trailer_cam: your machine hidden, no HUD).
#   bash tools/trailer/shots_v4.sh <out_dir> [shot ...]        (no shots: all of them)
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture_v4.sh" "$out" "$@"; }
LJ="--mission=hunt_laser --sortie-roll=zone:kitayama,start:pad,front:quiet,push:valley1,find:exact,arty:none,kill:assault,exit:bomb,extra:none,rtb:home --sortie-seed=5"
LJF="--mission=hunt_laser --sortie-roll=zone:kitayama,start:farp,front:engaged,push:valley1,find:exact,arty:none,kill:assault,exit:bomb,extra:none,rtb:home --sortie-seed=7"
CW="--mission=captain_wing --sortie-roll=zone:kitayama,start:patrol,main:charge,comp:none,extra:none,rtb:home --sortie-seed=3"
STORY="--auto=story --invuln --tough"
PEPE02="PEPE:male:chosuke,APU:male,KESTREL:female"

# --- the build-up: the briefing, the seat, the start-up ---
sel brief      && cap brief 46 --briefing-test=story_02:"$out/brief_png"
sel boot       && cap boot 12 $LJF --embark --cklook=0,-30
sel hands      && cap hands 11 --debug-scene=tr3_hands --cklook=0,-24 --realkeys=4@0.8,3@1.9,Y@3.0,W@3.8+3,LMB@4.6+3.6,4@8.9
# --- into position: no BETA yet ---
sel trchase    && cap trchase 14 --debug-scene=tr4_transit --trcam=1:chase:30:8
sel trtele     && cap trtele 14 --debug-scene=tr4_transit --trcam=2:tele:260:12
sel trcrane    && cap trcrane 12 --debug-scene=tr4_transit --trcam=3:crane:7:50
sel trunder    && cap trunder 10 --debug-scene=tr4_transit --trcam=2:under:200:7
sel trtop      && cap trtop 10 --debug-scene=tr4_transit --trcam=2:top:90
sel trfp       && cap trfp 12 --debug-scene=tr4_transit --cklook=0,-8
# --- over the herd, the line, the fight ---
sel noechase   && cap noechase 14 --debug-scene=tr3_noe --trcam=2:chase:34:9
sel noedolly   && cap noedolly 12 --debug-scene=tr3_noe --trcam=1:dolly:30:60 --trroll=-6 --trshake=1
sel noetop     && cap noetop 12 --debug-scene=tr3_noe --trcam=3:top:80
sel noefp      && cap noefp 12 --debug-scene=tr3_noe --cklook=0,-14
sel noecrane   && cap noecrane 12 --debug-scene=tr3_noe --trcam=2:crane:6:40
sel lineflyby  && cap lineflyby 16 --debug-scene=lj_line_engaged $STORY --trcam=2:flyby:300:30
sel lineshld   && cap lineshld 16 --debug-scene=lj_line_engaged $STORY --trcam=1:shoulder:14
sel leapside   && cap leapside 9 --debug-scene=tr3_leap --trcam=2:side:48
sel lasered    && cap lasered 14 --debug-scene=ff_lasers $STORY --trcam=1:chase:46:16
sel brshld     && cap brshld 16 --debug-scene=tr4_brawl --trcam=2:shoulder:12
sel brwhip     && cap brwhip 16 --debug-scene=tr4_brawl --trcam=1:whip:30:5 --trshake=0.6
sel brlow      && cap brlow 16 --debug-scene=tr4_brawl --trcam=3:low:22
sel brtele     && cap brtele 16 --debug-scene=tr4_brawl --trcam=2:tele:200:10
sel livefp     && TRAILER_NATIVE=1 cap livefp 36 --debug-scene=lj_nest --auto=live --invuln --tough
sel grside     && cap grside 12 --debug-scene=tr4_grapplers --trcam=grappler:side:26
sel grlow      && cap grlow 12 --debug-scene=tr4_grapplers --trcam=2:low:20 --trshake=0.8
sel dlow       && cap dlow 14 --debug-scene=tr4_destroyers --trcam=2:low:22
sel dside      && cap dside 14 --debug-scene=tr4_destroyers --trcam=2:side:70
sel dfront     && cap dfront 14 --debug-scene=tr4_destroyers --trcam=destroyer:front:45 --trroll=5
sel bombs      && cap bombs 30 $LJ --beat=exit_bomb --lasers-down --bomb-eta=8 $STORY --trcam=2:low
sel bombstop   && cap bombstop 30 $LJ --beat=exit_bomb --lasers-down --bomb-eta=8 $STORY --trcam=2:crane:10:70
sel swordnoe   && cap swordnoe 14 --debug-scene=sword_noe --realkeys=5@0.8 --cklook=0,-6
sel eaten      && TRAILER_CAST=$PEPE02 cap eaten 14 --debug-scene=tr3_eaten --cklook=0,-6
sel captchase  && cap captchase 16 $CW --beat=main_ch_race $STORY --trcam=11:chase
sel captdolly  && cap captdolly 16 $CW --beat=main_ch_race $STORY --trcam=11:dolly:-30:80
# --- the death candidates (2:00) ---
sel crush      && cap crush 11 --debug-scene=tr3_crush --cklook=0,-4
sel soldier    && cap soldier 18 --debug-scene=soldier_in_fp
sel laserdeath && cap laserdeath 8 --debug-scene=laser_death
sel tankin     && cap tankin 14 --debug-scene=tank_in_fp
# --- the title ---
sel menu       && cap menu 9 --menu-test="$out/menu_png"
echo ALL DONE
