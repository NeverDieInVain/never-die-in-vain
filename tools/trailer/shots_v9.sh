#!/usr/bin/env bash
# Trailer v9 captures (docs/trailer_plan_v9.md): the v6 / v8 rules (one Movie Maker run at a time, each quits itself,
# --audio-driver Dummy, --position 1900,600, test saves, 1080p60, the k89 Kagerou, the game's radio bus muted; your
# own TSF only ever from the cockpit: the exteriors film the AI wing, an ally, a BETA or a scripted camera, no HUD).
# v9 re-shoots what showed the old models (army vehicles v2, civilians v2, the stable tank commander) and takes the
# trailer out of the test map: Minato's quay and its ships, Kitayama's roads, Asagiri, the trench line, boarding B in
# the hangar; the loadouts firing; the losses (trailer_scenes.json tr9_*: scenes_v9.py).
#   bash tools/trailer/shots_v9.sh <out_dir> [shot ...]        (no shots: all of them)
# Run a copy (bash reads the script as it goes: never edit it while it runs); TRAILER_HERE=<repo> for a copy elsewhere.
here="${TRAILER_HERE:-$(cd "$(dirname "$0")/../.." && pwd)}"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture_v4.sh" "$out" "$@"; }
SM="--trsmooth=0.3"
FP="--nohud --nocomms"
REF="--mission=refugee_evac --sortie-roll=zone:kitayama,start:station,town:large,threat:one,support:army,comp:none,exit:last,rtb:home --sortie-seed=24 --auto=story --invuln --tough"

# --- the new models: the army (vehicles v2, the commander sat still) ---
sel allymlrs   && TRAILER_BARE=1 cap allymlrs 32 --allies-test --allycam=mlrs
sel allyhow    && TRAILER_BARE=1 cap allyhow 32 --allies-test --allycam=howitzer
sel allymbt    && TRAILER_BARE=1 cap allymbt 40 --allies-test --allycam=mbt:1
sel allyifv    && TRAILER_BARE=1 cap allyifv 40 --allies-test --allycam=ifv:1
sel allygal    && TRAILER_BARE=1 cap allygal 36 --allies-test --allycam=gallery
sel allies     && TRAILER_BARE=1 cap allies 76 --allies-test --allycam=tour
# --- the new models: civilians v2 and the buses (Kitayama, by road) ---
sel refcrowd   && cap refcrowd 26 $REF --beat=town_post --evaccam=crowd
sel reflot     && cap reflot 20 $REF --beat=town_post --evaccam=lot --evaccam-at=55,14,45
sel refbus     && cap refbus 20 $REF --beat=town_post --evaccam=convoy --evaccam-at=50,12,48
sel refroad    && cap refroad 26 $REF --beat=town_post --evaccam=road
# --- boarding B in the hangar (the kneel, the belly doors, the hoist) ---
sel boardb     && cap boardb 18 --mission=tutorial_02 --embark --nocomms --subs=off
sel boardpad   && cap boardpad 16 --mission=story_01 --embark --nocomms --subs=off
# --- Minato (the coast by sea): the quay, the ships alongside, the crowds walking down, the Destroyer-class pack ---
COAST="--mission=refugee_evac --sortie-roll=zone:coast,start:station,town:port,threat:sea,support:guns,comp:none,exit:ships,rtb:home --sortie-seed=25 --auto=story --invuln --tough"
sel minships   && cap minships 24 $COAST --beat=town_post --evac-events=none --evaccam=ships --evaccam-at=170,45,50
sel minquay    && cap minquay 24 $COAST --beat=exit_ships_call --evac-events=none --evaccam=muster --evaccam-at=120,35,55
sel mincrowd   && cap mincrowd 24 $COAST --beat=town_post --evac-events=none --evaccam=crowd --evaccam-at=45,12,50
HL="--mission=refugee_evac --sortie-roll=zone:coast,start:station,town:port,threat:one,support:none,comp:grapplers,exit:ships,rtb:home,strain:heavy --sortie-seed=616 --sortie-grade=B --auto=story --invuln --tough --evac-events=none --beat=exit_ships_call --hl-ships-after=15"
sel minhl      && cap minhl 78 $HL --evaccam=ships --evaccam-at=260,60,55
sel minhl2     && cap minhl2 76 $HL --evaccam=ships --evaccam-at=105,26,40
sel mindd      && cap mindd 30 $COAST --beat=town_post --evac-events=destroyers@1 --trcam=destroyer:low:30 $SM
sel ddtown     && cap ddtown 16 --debug-scene=tr9_minato_dd --trcam=2:side:55 --trlook=0,6,0 $SM
sel ddtownlow  && cap ddtownlow 16 --debug-scene=tr9_minato_dd --trcam=2:shoulder:16 $SM
# --- real ground: Kitayama (Kamiyama, the Midori line), Asagiri (the temple, the town) ---
sel kitachase  && cap kitachase 14 --debug-scene=tr9_kita_transit --trcam=2:chase:40:10 $SM
sel kitacrane  && cap kitacrane 14 --debug-scene=tr9_kita_transit --trcam=3:crane:7:60 $SM
sel asachase   && cap asachase 14 --debug-scene=tr9_asa_transit --trcam=2:chase:40:12 $SM
sel asatele    && cap asatele 14 --debug-scene=tr9_asa_transit --trcam=2:tele:300:16 $SM
sel asashiden  && cap asashiden 14 --debug-scene=tr9_asa_shiden --trcam=1:dolly:-30:50 --trroll=4 $SM
# --- the loadouts firing ---
sel guns4front && cap guns4front 16 --debug-scene=tr9_guns4 --trcam=2:front:38 $SM
sel guns4side  && cap guns4side 16 --debug-scene=tr9_guns4 --trcam=2:side:30 $SM
sel guns4shld  && cap guns4shld 16 --debug-scene=tr9_guns4 --trcam=2:shoulder:12 $SM
sel guns4fp    && cap guns4fp 10 --debug-scene=tr9_guns4_fp $FP --cklook=0,-6 --rk-aim=-6 --realkeys=T@0.3,LMB@1.2+8.5,RMB@1.2+8.5
sel mixwhip    && cap mixwhip 18 --debug-scene=tr9_mixed --trcam=2:whip:24:6 --trshake=0.6
sel mixstorm   && cap mixstorm 18 --debug-scene=tr9_mixed --trcam=3:shoulder:13 $SM
sel mixheavy   && cap mixheavy 18 --debug-scene=tr9_mixed --trcam=1:side:34 $SM
sel heavy57    && cap heavy57 16 --debug-scene=tr9_heavy --trcam=2:low:22 $SM
# --- the losses ---
sel lasedchase && cap lasedchase 18 --debug-scene=tr9_lased --trcam=3:chase:45:12 --trlook=0,40,0 --wing-climb=2@1.5,1@3 $SM
sel lasedside  && cap lasedside 18 --debug-scene=tr9_lased --trcam=3:side:70 --trlook=0,50,0 --wing-climb=2@1.5,1@3 $SM
sel lased2     && cap lased2 18 --debug-scene=tr9_lased --trcam=2:chase:55:6 --wing-climb=2@1.5,1@3 $SM
sel lased1     && cap lased1 18 --debug-scene=tr9_lased --trcam=1:side:110 --wing-climb=2@1.5,1@3 $SM
sel lasedfp    && cap lasedfp 18 --debug-scene=tr9_lased $FP --cklook=0,14 --wing-climb=2@1.5,1@3
sel ddcrush    && cap ddcrush 14 --debug-scene=tr9_ddcrush --trcam=2:side:45 $SM
sel grcrush    && cap grcrush 16 --debug-scene=tr9_grcrush --trcam=2:orbit:30:8 $SM
sel ejectside  && cap ejectside 12 --debug-scene=tr9_eject --trcam=2:side:75 --trlook=0,0,-40 $SM
sel ejectfar   && cap ejectfar 12 --debug-scene=tr9_eject --trcam=2:front:90 $SM
sel fortimpale && cap fortimpale 16 --debug-scene=tr9_fort_impale --trcam=2:side:60 --trlook=0,10,0 $SM
# --- the death from the seat (v9: the Fort-class stinger through the screen) ---
sel fortdeath  && cap fortdeath 12 --debug-scene=tr9_fort_death $FP --cklook=0,6 --realkeys=LMB@0.5+11,RMB@0.5+11
sel fortdeath2 && cap fortdeath2 10 --debug-scene=tr9_fort_death_close $FP --cklook=0,10 --realkeys=LMB@0.3+9,RMB@0.3+9
echo ALL DONE
