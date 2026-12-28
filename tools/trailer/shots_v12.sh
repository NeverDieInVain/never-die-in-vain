#!/usr/bin/env bash
# Trailer v12 captures (docs/trailer_plan_v12.md): the v6-v11 rules (one Movie Maker run at a time, each quits itself,
# --audio-driver Dummy, --position 1900,600 with the user args after --, test saves, 1080p60, the k89 Kagerou, the game's
# radio bus muted; your own TSF only ever from the cockpit). v12, the Developer's notes on v11:
#   - before the drop: flying without the swarm (Kitayama / Asagiri transits, no BETA): kita*, asa* below;
#   - 02's laser death framed so its explosion reads (the side, far enough out for the fireball): lasedx*;
#   - after the drop: the dual-sword 360 spin (tr12_spin: scenes_v12.py), the herd-approach shots re-made there;
#   - re-shoot what showed old assets: the infantry (v2, Type 88 helmets: the trench, the howitzer crew), the k89's
#     exteriors from v6's captures (2026-10-21, before the back door / belly doors / climbing legs);
#   - the sea shots LAST (the water upgrade): SEA=1 runs only them.
#   bash tools/trailer/shots_v12.sh <out_dir> [shot ...]        (no shots: all but the sea; SEA=1: only the sea)
# Run a copy (bash reads the script as it goes); TRAILER_HERE=<repo> for a copy run from elsewhere.
here="${TRAILER_HERE:-$(cd "$(dirname "$0")/../.." && pwd)}"
out="$1"; shift
ONLY=("$@")
sel() {
	if [ ${#ONLY[@]} -eq 0 ]; then
		case " $SEA_SHOTS " in *" $1 "*) [ -n "${SEA:-}" ]; return;; esac
		[ -z "${SEA:-}" ]; return
	fi
	for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1
}
SEA_SHOTS="fleet fleetbar cardeck carlift carchase minquay minhl3 ddtown"
cap() { bash "$here/tools/trailer/capture_v4.sh" "$out" "$@"; }
SM="--trsmooth=0.3"
FP="--nohud --nocomms"
WEAVE="--trbank=0.22 --trsway=2.5,0.3"

# --- 0:49, 02 lased: from the side, far enough out that the fireball reads round the machine (lased1's framing) ---
LZ="--debug-scene=tr9_lased --wing-climb=2@1.5,1@3"
sel lasedx     && cap lasedx 18 $LZ --trcam=2:side:110 $SM
sel lasedx2    && cap lasedx2 18 $LZ --trcam=2:side:80 --trlook=0,20,0 $SM
sel lasedx3    && cap lasedx3 18 $LZ --trcam=3:chase:70:18 --trlook=0,60,0 $SM
# --- the dual-sword 360 spin (the MELEE AI's, both blades) ---
sel spinorbit  && cap spinorbit 20 --debug-scene=tr12_spin --meleelog --trcam=2:orbit:34:6 $SM
sel spinlow    && cap spinlow 20 --debug-scene=tr12_spin --meleelog --trcam=2:low:20 $SM
sel spinfix    && cap spinfix 20 --debug-scene=tr12_spin --meleelog --trcam=2:flyby:36:-10 $SM
# (spinfp, the double spin from the seat with Q+E, was tried: the view clipped into the hull mid-spin; v8's swordfp stays)
# --- before the drop: flying, no swarm (the tension) ---
sel kitalow    && cap kitalow 14 --debug-scene=tr9_kita_transit --trcam=2:low:20 $SM
sel kitatop    && cap kitatop 14 --debug-scene=tr9_kita_transit --trcam=2:top:60 $SM
sel kitatele   && cap kitatele 14 --debug-scene=tr9_kita_transit --trcam=2:tele:260:12 $SM
sel kitafp     && cap kitafp 12 --debug-scene=tr9_kita_transit $FP --cklook=0,-8
sel asalow     && cap asalow 14 --debug-scene=tr9_asa_transit --trcam=2:low:22 $SM
sel asashld    && cap asashld 14 --debug-scene=tr9_asa_transit --trcam=2:shoulder:14 $SM
# --- infantry v2 (Type 88 helmets, camouflage) ---
LJT="--debug-scene=tr10_trench --weather=clear,fog=0,ash=0.2 --chase --auto=story --invuln --nohud --nocomms"
sel ljtrenchguns && cap ljtrenchguns 24 $LJT --dcam=guns
sel allyhow    && TRAILER_BARE=1 cap allyhow 32 --allies-test --allycam=howitzer
# --- the herd approach, now after the drop (re-made: v5/v6's were 2026-10-21's k89) ---
sel noechase   && cap noechase 12 --debug-scene=tr3_noe --trcam=2:chase:40:11 $SM
sel noetop     && cap noetop 12 --debug-scene=tr3_noe --trcam=3:top:80 $SM
sel noefp      && cap noefp 12 --debug-scene=tr3_noe --cklook=0,-14
sel lonelow2   && cap lonelow2 12 --debug-scene=tr6_lone --trcam=2:low:34 --trlook=0,4,0 $SM
sel loneside   && cap loneside 12 --debug-scene=tr6_lone --trcam=2:side:34 --trlook=0,2,-34 $SM
# --- the k89 exteriors from v6's captures (the current model) ---
sel weavelow   && cap weavelow 18 --debug-scene=tr6_weave --trcam=1:low:20 $WEAVE $SM
sel lineshld   && cap lineshld 16 --debug-scene=tr6_line --trcam=2:shoulder:14 $SM
sel brguard    && cap brguard 16 --debug-scene=tr6_brawl_guard --trcam=3:low:22 $SM
sel ringlow    && cap ringlow 20 --debug-scene=tr6_ring --trcam=2:shoulder:12 $SM
sel ringorbit  && cap ringorbit 20 --debug-scene=tr6_ring --trcam=me:orbit:42:12 $SM
sel bladeace   && cap bladeace 20 --debug-scene=cqbai_beta_ace --trcam=2:shoulder:14 $SM
sel bladeside  && cap bladeside 20 --debug-scene=cqbai_beta_ace --trcam=2:side:34 $SM
sel bladeorder && cap bladeorder 16 --debug-scene=cqbai_blades_order --trcam=3:chase:30:9 $SM
sel dfront     && cap dfront 14 --debug-scene=tr4_destroyers --trcam=destroyer:front:45 --trroll=5 $SM
# --- the sea (LAST: SEA=1 once the water upgrade is merged) ---
CARRIER="res://scenes/carrier/carrier_launch.tscn"
FLEET="res://scenes/carrier/bombardment.tscn"
COAST="--mission=refugee_evac --sortie-roll=zone:coast,start:station,town:port,threat:sea,support:guns,comp:none,exit:ships,rtb:home --sortie-seed=25 --auto=story --invuln --tough"
HL="--mission=refugee_evac --sortie-roll=zone:coast,start:station,town:port,threat:one,support:none,comp:grapplers,exit:ships,rtb:home,strain:heavy --sortie-seed=616 --sortie-grade=B --auto=story --invuln --tough --evac-events=none --beat=exit_ships_call --hl-ships-after=15"
sel fleet      && TRAILER_SCENE=$FLEET cap fleet 25 --bship-cam=director
sel fleetbar   && TRAILER_SCENE=$FLEET cap fleetbar 14 --bship-cam=barrels
sel cardeck    && TRAILER_SCENE=$CARRIER cap cardeck 14 --carrier-ui=off --carrier-cam=deck_wide
sel carlift    && TRAILER_SCENE=$CARRIER cap carlift 22 --carrier-ui=off --carrier-cam=liftoff
sel carchase   && TRAILER_SCENE=$CARRIER cap carchase 28 --carrier-ui=off --carrier-cam=chase
sel minquay    && cap minquay 24 $COAST --beat=exit_ships_call --evac-events=none --evaccam=muster --evaccam-at=120,35,55
sel minhl3     && cap minhl3 76 $HL --weather=clear,fog=0,ash=0 --evaccam=ships --evaccam-at=70,16,34
sel ddtown     && cap ddtown 16 --debug-scene=tr9_minato_dd --trcam=2:side:55 --trlook=0,6,0 $SM
echo ALL DONE
