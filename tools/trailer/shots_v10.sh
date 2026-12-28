#!/usr/bin/env bash
# Trailer v10 captures (docs/trailer_plan_v10.md): the v6 / v8 / v9 rules (one Movie Maker run at a time, each quits itself,
# --audio-driver Dummy, --position 1900,600, test saves, 1080p60, the k89 Kagerou, the game's radio bus muted; your own TSF
# only ever from the cockpit). v10 re-shoots every shot showing the Fort-class's stinger (fort_v1.py authored_spike), the
# straight-up climbs (mech_model.gd: the climb's neutral hang), the death from the seat held longer, and v9's weak spots:
# the Minato ship shot (clear weather, closer), the crowd and the pod (closer, longer lens), a real trench line (LASERJAGD's
# DEFENCES trench sections) with infantry and the army's vehicles.
#   bash tools/trailer/shots_v10.sh <out_dir> [shot ...]        (no shots: all of them)
# Run a copy (bash reads the script as it goes); TRAILER_HERE=<repo> for a copy run from elsewhere.
here="${TRAILER_HERE:-$(cd "$(dirname "$0")/../.." && pwd)}"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture_v4.sh" "$out" "$@"; }
SM="--trsmooth=0.3"
FP="--nohud --nocomms"
WEAVE="--trbank=0.22 --trsway=2.5,0.3"
CARRIER="res://scenes/carrier/carrier_launch.tscn"

# --- the Fort-class's stinger (the authored barb) ---
sel fortimpale && cap fortimpale 16 --debug-scene=tr9_fort_impale --trcam=2:side:60 --trlook=0,10,0 $SM
sel stingshld  && cap stingshld 16 --debug-scene=tr9_fort_impale --trcam=2:shoulder:16 $SM
sel fortorbit  && cap fortorbit 16 --debug-scene=tr9_fort_impale --trcam=fort:orbit:150:25 $SM
sel fortfp     && cap fortfp 10 --debug-scene=tr6_fort_fp $FP --cklook=0,-4
sel fortsword2 && cap fortsword2 12 --debug-scene=tr6_fort_sword2 $FP --cklook=0,6 --realkeys=5@0.6
sel fortdeath2 && cap fortdeath2 12 --debug-scene=tr9_fort_death_close $FP --cklook=0,10 --realkeys=LMB@0.3+9,RMB@0.3+9
# --- the climbs (the neutral hang) ---
sel weavechase && cap weavechase 18 --debug-scene=tr6_weave --trcam=2:chase:26:5 $WEAVE $SM
sel carlift    && TRAILER_SCENE=$CARRIER cap carlift 22 --carrier-ui=off --carrier-cam=liftoff
sel carchase  && TRAILER_SCENE=$CARRIER cap carchase 28 --carrier-ui=off --carrier-cam=chase
sel climbside  && cap climbside 9 --debug-scene=tr10_climb --trcam=2:side:55 --trlook=0,4,0 --wing-climb=2@1.5 $SM
# --- v9's weak spots ---
HL="--mission=refugee_evac --sortie-roll=zone:coast,start:station,town:port,threat:one,support:none,comp:grapplers,exit:ships,rtb:home,strain:heavy --sortie-seed=616 --sortie-grade=B --auto=story --invuln --tough --evac-events=none --beat=exit_ships_call --hl-ships-after=15"
sel minhl3     && cap minhl3 76 $HL --weather=clear,fog=0,ash=0 --evaccam=ships --evaccam-at=70,16,34
COAST="--mission=refugee_evac --sortie-roll=zone:coast,start:station,town:port,threat:sea,support:guns,comp:none,exit:ships,rtb:home --sortie-seed=25 --auto=story --invuln --tough"
sel mincrowd2  && cap mincrowd2 24 $COAST --beat=town_post --evac-events=none --evaccam=crowd --evaccam-at=24,5,30
sel ejectside2 && cap ejectside2 12 --debug-scene=tr9_eject --trcam=2:side:38 --trfov=40 --trlook=0,3,10 $SM
sel ejectfar2  && cap ejectfar2 12 --debug-scene=tr9_eject --trcam=2:front:60 --trfov=36 $SM
LJT="--debug-scene=tr10_trench --weather=clear,fog=0,ash=0.2 --chase --auto=story --invuln --nohud --nocomms"
sel ljtrench   && cap ljtrench 26 $LJT --dcam=ground
sel ljtrenchnoe && cap ljtrenchnoe 16 $LJT --dcam=noe
sel ljtrenchtsf && cap ljtrenchtsf 16 $LJT --dcam=tsf
sel ljtrenchguns && cap ljtrenchguns 24 $LJT --dcam=guns
echo ALL DONE
