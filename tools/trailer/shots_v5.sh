#!/usr/bin/env bash
# Trailer v5 captures (docs/trailer_plan_v5.md): one Movie Maker run at a time (each quits itself, no sound
# out, test saves), 1080p60, the k89 Kagerou, the current kit. Same rules as v4: your own TSF only ever from
# the cockpit; the exterior shots film the AI wing or a BETA (--trcam), no HUD. v5 adds the carrier and the
# fleet (their own scenes: TRAILER_SCENE), the story missions, the melee AI, the lounge and the funeral, and
# --trsmooth (main.gd: the trailer camera eased round a smoothed subject).
#   bash tools/trailer/shots_v5.sh <out_dir> [shot ...]        (no shots: all of them)
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture_v4.sh" "$out" "$@"; }
LJ="--mission=hunt_laser --sortie-roll=zone:kitayama,start:pad,front:quiet,push:valley1,find:exact,arty:none,kill:assault,exit:bomb,extra:none,rtb:home --sortie-seed=5"
LJF="--mission=hunt_laser --sortie-roll=zone:kitayama,start:farp,front:engaged,push:valley1,find:exact,arty:none,kill:assault,exit:bomb,extra:none,rtb:home --sortie-seed=7"
CW="--mission=captain_wing --sortie-roll=zone:kitayama,start:patrol,main:charge,comp:none,extra:none,rtb:home --sortie-seed=3"
SND="--mission=search_destroy --sortie-roll=zone:asagiri,start:pad --sortie-seed=173"
STORY="--auto=story --invuln --tough"
SM="--trsmooth=0.35"
PEPE02="PEPE:male:chosuke,APU:male,KESTREL:female"
CARRIER="res://scenes/carrier/carrier_launch.tscn"
FLEET="res://scenes/carrier/bombardment.tscn"

# --- the carrier and the fleet (their own scenes) ---
sel carrier    && TRAILER_SCENE=$CARRIER cap carrier 27 --carrier-ui=off
sel carhangar  && TRAILER_SCENE=$CARRIER cap carhangar 9 --carrier-ui=off --carrier-cam=hangar
sel carelev    && TRAILER_SCENE=$CARRIER cap carelev 11 --carrier-ui=off --carrier-cam=elevator
sel cardeck    && TRAILER_SCENE=$CARRIER cap cardeck 14 --carrier-ui=off --carrier-cam=deck_wide
sel carlift    && TRAILER_SCENE=$CARRIER cap carlift 22 --carrier-ui=off --carrier-cam=liftoff
sel carchase   && TRAILER_SCENE=$CARRIER cap carchase 28 --carrier-ui=off --carrier-cam=chase
sel fleet      && TRAILER_SCENE=$FLEET cap fleet 25 --bship-cam=director
sel fleetbar   && TRAILER_SCENE=$FLEET cap fleetbar 12 --bship-cam=barrels
sel fleetlas   && TRAILER_SCENE=$FLEET cap fleetlas 16 --bship-cam=lasers
sel fleetnight && TRAILER_SCENE=$FLEET cap fleetnight 14 --bship-cam=broadside --bship-tod=night
# --- the build-up: the briefing, the seat, the start-up ---
sel brief      && cap brief 46 --briefing-test=story_02:"$out/brief_png"
sel boot       && cap boot 12 $LJF --embark --cklook=0,-30
sel hands      && cap hands 11 --debug-scene=tr3_hands --cklook=0,-24 --realkeys=4@0.8,3@1.9,Y@3.0,W@3.8+3,LMB@4.6+3.6,4@8.9
# --- into position: no BETA yet (NOE, the tree wash) ---
sel trchase    && cap trchase 12 --debug-scene=tr4_transit --trcam=1:chase:46:12 $SM
sel trtele     && cap trtele 12 --debug-scene=tr4_transit --trcam=2:tele:260:12 $SM
sel trcrane    && cap trcrane 12 --debug-scene=tr4_transit --trcam=3:crane:7:50 $SM
sel trunder    && cap trunder 10 --debug-scene=tr4_transit --trcam=2:under:200:7
sel trtop      && cap trtop 10 --debug-scene=tr4_transit --trcam=2:top:90 $SM
sel trfp       && cap trfp 12 --debug-scene=tr4_transit --cklook=0,-8
sel trdolly    && cap trdolly 10 --debug-scene=tr4_transit --trcam=1:dolly:-26:50 --trroll=4 $SM
# --- over the herd ---
sel noechase   && cap noechase 12 --debug-scene=tr3_noe --trcam=2:chase:40:11 $SM
sel noedolly   && cap noedolly 12 --debug-scene=tr3_noe --trcam=1:dolly:30:60 --trroll=-6 --trshake=1 $SM
sel noetop     && cap noetop 12 --debug-scene=tr3_noe --trcam=3:top:80 $SM
sel noefp      && cap noefp 12 --debug-scene=tr3_noe --cklook=0,-14
sel noecrane   && cap noecrane 12 --debug-scene=tr3_noe --trcam=2:crane:6:40 $SM
# --- the Laser-class ---
sel lasered    && cap lasered 14 --debug-scene=ff_lasers $STORY --trcam=1:chase:46:16 $SM
sel laserfire  && cap laserfire 12 --debug-scene=tr_laser_fire --nohud --cklook=0,-4
# --- the horde ---
sel leapside   && cap leapside 9 --debug-scene=tr3_leap --trcam=2:side:48 $SM
sel grside     && cap grside 12 --debug-scene=tr4_grapplers --trcam=grappler:side:26 $SM
sel grlow      && cap grlow 12 --debug-scene=tr4_grapplers --trcam=2:low:20 --trshake=0.8
sel dlow       && cap dlow 14 --debug-scene=tr4_destroyers --trcam=2:low:22
sel dside      && cap dside 14 --debug-scene=tr4_destroyers --trcam=2:side:70 $SM
sel dfront     && cap dfront 14 --debug-scene=tr4_destroyers --trcam=destroyer:front:45 --trroll=5 $SM
sel brshld     && cap brshld 16 --debug-scene=tr4_brawl --trcam=2:shoulder:12 $SM
sel brwhip     && cap brwhip 16 --debug-scene=tr4_brawl --trcam=1:whip:30:5 --trshake=0.6
sel brlow      && cap brlow 16 --debug-scene=tr4_brawl --trcam=3:low:22 $SM
sel brtele     && cap brtele 16 --debug-scene=tr4_brawl --trcam=2:tele:200:10 $SM
# --- close combat ---
sel swordnoe   && cap swordnoe 14 --debug-scene=sword_noe --realkeys=5@0.8 --cklook=0,-6
sel bladeace   && cap bladeace 20 --debug-scene=cqbai_beta_ace --trcam=2:shoulder:14 $SM
sel bladeside  && cap bladeside 20 --debug-scene=cqbai_beta_ace --trcam=2:side:34 $SM
sel bladeorder && cap bladeorder 16 --debug-scene=cqbai_blades_order --trcam=3:chase:30:9 $SM
sel scrape     && cap scrape 12 --debug-scene=sword_dual_grab --nohud --cklook=0,-10
sel shield     && cap shield 14 --debug-scene=shield_sword --nohud --realkeys=LMB@2+0.2,LMB@3.4+0.2,LMB@5+0.2,LMB@7+0.2
sel retro      && cap retro 10 --debug-scene=retro_burn --nohud --realkeys=C@3,C@3.12,C@5+20
# --- the bombers (LASERJAGD's payoff) ---
sel bombs      && cap bombs 30 $LJ --beat=exit_bomb --lasers-down --bomb-eta=8 $STORY --trcam=2:low
sel bombstop   && cap bombstop 30 $LJ --beat=exit_bomb --lasers-down --bomb-eta=8 $STORY --trcam=2:crane:10:70
sel bombfront  && cap bombfront 30 $LJ --beat=exit_bomb --lasers-down --bomb-eta=8 $STORY --chase --frontcam --nohud
sel stream     && cap stream 30 $LJ --beat=exit_bomb --lasers-down --bomb-eta=8 $STORY --chase --streamcam=8-30 --nohud
# --- the story ---
sel ffstand    && cap ffstand 16 --debug-scene=ff_laststand $STORY --trcam=2:chase:30:10 $SM
sel fffarm     && cap fffarm 16 --debug-scene=ff_farm $STORY --trcam=2:chase:40:12 $SM
sel ffdepot    && cap ffdepot 16 --debug-scene=ff_grapplers $STORY --trcam=2:shoulder:14 $SM
sel captchase  && cap captchase 16 $CW --beat=main_ch_race $STORY --trcam=11:chase:40:12 $SM
sel captdolly  && cap captdolly 16 $CW --beat=main_ch_race $STORY --trcam=11:dolly:-30:80 $SM
sel captfront  && cap captfront 20 $CW --beat=main_ch_fight $STORY --chase --frontcam --nohud
sel sndtele    && cap sndtele 30 $SND $STORY --trcam=2:tele:300:20 $SM
sel sndchase   && cap sndchase 30 $SND $STORY --trcam=2:chase:50:14 $SM
sel funeral    && TRAILER_SCENE=res://funeral.tscn cap funeral 30
# --- the seat goes dark (the death candidates) ---
sel crush      && cap crush 11 --debug-scene=tr3_crush --cklook=0,-4
sel tankin     && cap tankin 14 --debug-scene=tank_in_fp
sel eaten      && TRAILER_CAST=$PEPE02 cap eaten 14 --debug-scene=tr3_eaten --cklook=0,-6
# --- the lounge ---
sel lounge     && TRAILER_BARE=1 cap lounge 30 --lounge-test-runaround="$out/lounge_png"
sel bb         && TRAILER_BARE=1 cap bb 24 --lounge-test-bb=solo:"$out/bb_png"
sel tv         && TRAILER_BARE=1 cap tv 30 --lounge-test-tvclip="$out/tv_png"
# --- round 2 (after the first review): the carpet up close, the stream, the woods, the story's peaks ---
BOMB="$LJ --beat=exit_bomb --lasers-down --bomb-eta=8 $STORY --chase --frontcam --nohud --nocomms"
sel carpetlow  && cap carpetlow 34 $BOMB --frontcam-at=700,45
sel carpetside && cap carpetside 34 $BOMB --frontcam-at=500,20,450
sel carpethigh && cap carpethigh 34 $BOMB --frontcam-at=1200,160
sel stream2    && cap stream2 34 $BOMB --frontcam-at=700,45 --streamcam=8-24
sel woods      && cap woods 14 --debug-scene=ff_run $STORY --trcam=2:chase:34:9 $SM
sel woodslow   && cap woodslow 14 --debug-scene=ff_run $STORY --trcam=2:low:26 $SM
sel woodsfp    && cap woodsfp 14 --debug-scene=ff_run $STORY --nohud --nocomms --cklook=0,-10
sel kurosawa   && cap kurosawa 20 --debug-scene=ff_kurosawa $STORY --trcam=1:side:50 $SM
sel kuroshld   && cap kuroshld 20 --debug-scene=ff_kurosawa $STORY --trcam=2:shoulder:14 $SM
sel grside2    && cap grside2 12 --debug-scene=tr4_grapplers --trcam=2:side:60 $SM
sel laserdeath && cap laserdeath 8 --debug-scene=laser_death --nohud --nocomms
sel sndhunt    && cap sndhunt 34 $SND --beat=hunt $STORY --trcam=2:chase:50:14 $SM
sel sndhtele   && cap sndhtele 34 $SND --beat=hunt $STORY --trcam=2:tele:320:30 $SM
# --- round 3: the carpet without the speed lines or the flight plan's ribbon ---
BOMB3="$BOMB --nospeedfx --flightplan=map"
sel carpet3a   && cap carpet3a 32 $BOMB3 --frontcam-at=700,45
sel carpet3b   && cap carpet3b 32 $BOMB3 --frontcam-at=450,70,-380
sel carpet3c   && cap carpet3c 32 $BOMB3 --frontcam-at=1500,22
sel stream3    && cap stream3 26 $BOMB3 --frontcam-at=700,45 --streamcam=8-26
# --- round 4: the same, no rain (the mission's rain streaks read as lines radiating from the frame's top) ---
BOMB4="$BOMB3 --weather=overcast"
sel carpet4a   && cap carpet4a 32 $BOMB4 --frontcam-at=700,45
sel carpet4b   && cap carpet4b 32 $BOMB4 --frontcam-at=450,70,-380
sel carpet4c   && cap carpet4c 32 $BOMB4 --frontcam-at=1500,22
sel stream4    && cap stream4 26 $BOMB4 --frontcam-at=700,45 --streamcam=8-26
# --- round 5: Asagiri's long lens without the flight plan's ribbon ---
sel sndhtele2  && cap sndhtele2 8 $SND --beat=hunt $STORY --trcam=2:tele:320:30 $SM --flightplan=map
# --- the title ---
sel menu       && TRAILER_BARE=1 cap menu 9 --menu-test="$out/menu_png"
echo ALL DONE
