#!/usr/bin/env bash
# Trailer v6 captures (docs/trailer_plan_v6.md): the v5 rules (one Movie Maker run at a time, each quits itself,
# --audio-driver Dummy, --position 1900,600, test saves, 1080p60, the k89 Kagerou; your own TSF only ever from
# the cockpit: the exteriors film the AI wing, an ally, a BETA or the Fort-class with --trcam, no HUD) plus the
# game's radio bus muted (capture_v4.sh --mute-radio). v6 adds the wider military (the allies showcase, the
# front line's trench, the refugees), squads in their own liveries (trailer_scenes.json tr6_*: a wing entry's
# "livery", "allies" past the four slots, "post"), the Fort-class (--trcam=fort:...), the weave at the drop
# (--trbank / --trsway) and the laser death mid-fight. Shots reused from v5 are copied from its captures (the
# cut_v6.json "v5" list); shots_v5.sh re-makes them.
#   bash tools/trailer/shots_v6.sh <out_dir> [shot ...]        (no shots: all of them)
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture_v4.sh" "$out" "$@"; }
SM="--trsmooth=0.3"
WEAVE="--trbank=0.22 --trsway=2.5,0.3"
REF="--mission=refugee_evac --sortie-roll=zone:kitayama,start:station,town:large,threat:one,support:army,comp:none,exit:last,rtb:home --sortie-seed=24 --auto=story --invuln --tough"
FRONT="--mission=dev_frontline --auto=standstill --solo --chase"

# --- the wider military (build-up: nobody fighting yet) ---
sel refcrowd   && cap refcrowd 26 $REF --beat=town_post --evaccam=crowd
sel refconvoy  && cap refconvoy 26 $REF --beat=town_post --evaccam=convoy
sel refroad    && cap refroad 26 $REF --beat=town_post --evaccam=road
sel reflot     && cap reflot 20 $REF --beat=town_post --evaccam=lot --evaccam-at=55,14,45
sel refbus     && cap refbus 20 $REF --beat=town_post --evaccam=convoy --evaccam-at=50,12,48
sel trench     && cap trench 20 $FRONT --dcam=ground
sel frontguns  && cap frontguns 40 $FRONT --dcam=guns
sel allies     && TRAILER_BARE=1 cap allies 76 --allies-test --allycam=tour
sel allymlrs   && TRAILER_BARE=1 cap allymlrs 32 --allies-test --allycam=mlrs
sel allyhow    && TRAILER_BARE=1 cap allyhow 32 --allies-test --allycam=howitzer
sel allymbt    && TRAILER_BARE=1 cap allymbt 72 --allies-test --allycam=mbt:1
# --- squads in their own liveries, into position (no BETA) ---
sel shtele     && cap shtele 12 --debug-scene=tr6_transit_shiden --trcam=2:tele:260:12 $SM
sel shdolly    && cap shdolly 12 --debug-scene=tr6_transit_shiden --trcam=1:dolly:-26:50 --trroll=4 $SM
sel gdchase    && cap gdchase 12 --debug-scene=tr6_transit_guard --trcam=2:chase:40:10 $SM
sel gdunder    && cap gdunder 10 --debug-scene=tr6_transit_guard --trcam=2:under:200:7
sel zrcrane    && cap zrcrane 12 --debug-scene=tr6_transit_zero --trcam=3:crane:7:50 $SM
# --- the lone ace before the drop ---
sel lonelow    && cap lonelow 12 --debug-scene=tr6_lone --trcam=2:low:18 $SM
sel lonefront  && cap lonefront 12 --debug-scene=tr6_lone --trcam=2:shoulder:16 $SM
sel loneside   && cap loneside 12 --debug-scene=tr6_lone --trcam=2:side:34 --trlook=0,2,-34 $SM
sel lonelow2   && cap lonelow2 12 --debug-scene=tr6_lone --trcam=2:low:34 --trlook=0,4,0 $SM
# --- THE DROP: the weave through the herd ---
sel weavechase && cap weavechase 18 --debug-scene=tr6_weave --trcam=2:chase:26:5 $WEAVE $SM
sel weavelow   && cap weavelow 18 --debug-scene=tr6_weave --trcam=1:low:20 $WEAVE $SM
sel weavefp    && cap weavefp 14 --debug-scene=tr6_weave_fp --nohud --nocomms --cklook=0,-12 \
	--realkeys=D@0.9+1.0,A@2.1+1.1,D@3.4+1.0,A@4.6+1.1,D@5.9+1.0,A@7.1+1.1,D@8.4+1.0,A@9.6+1.1,D@10.9+1.0,A@12.1+1.1
# --- the montage ---
sel ringorbit  && cap ringorbit 20 --debug-scene=tr6_ring --trcam=me:orbit:42:12 $SM
sel ringlow    && cap ringlow 20 --debug-scene=tr6_ring --trcam=2:shoulder:12 $SM
sel ringtop    && cap ringtop 20 --debug-scene=tr6_ring --trcam=me:top:75 $SM
sel brzero     && cap brzero 16 --debug-scene=tr6_brawl_zero --trcam=2:shoulder:12 $SM
sel brshiden   && cap brshiden 16 --debug-scene=tr6_brawl_shiden --trcam=1:whip:30:5 --trshake=0.6
sel brguard    && cap brguard 16 --debug-scene=tr6_brawl_guard --trcam=3:low:22 $SM
sel fortfp     && cap fortfp 10 --debug-scene=tr6_fort_fp --nohud --nocomms --cklook=0,-4
sel fortwing   && cap fortwing 12 --debug-scene=tr6_fort_wing --trcam=2:chase:34:8 $SM
sel fortlow    && cap fortlow 12 --debug-scene=tr6_fort_wing --trcam=fort:front:160 $SM
sel fortsword  && cap fortsword 12 --debug-scene=tr6_fort_sword --nohud --nocomms --cklook=0,-4 --realkeys=5@0.6
sel fortsword2 && cap fortsword2 12 --debug-scene=tr6_fort_sword2 --nohud --nocomms --cklook=0,6 --realkeys=5@0.6
sel fortknee   && cap fortknee 10 --debug-scene=tr6_fort_knee_a --nohud --nocomms --cklook=0,0 --realkeys=5@0.3
sel fortknee2  && cap fortknee2 10 --debug-scene=tr6_fort_knee_b --nohud --nocomms --cklook=0,0 --realkeys=5@0.3
# (lj_hold's line in fog under the laser-ceiling hologram, and its --frontcam too far: not used; v6's own line instead)
sel linehold   && cap linehold 30 --debug-scene=lj_hold --trcam=2:shoulder:14 $SM
sel linefront  && cap linefront 30 --debug-scene=lj_hold --chase --frontcam --nohud --nocomms --frontcam-at=160,30
sel linelow    && cap linelow 16 --debug-scene=tr6_line --trcam=me:low:30 --trlook=0,0,0 $SM
sel lineshld   && cap lineshld 16 --debug-scene=tr6_line --trcam=2:shoulder:14 $SM
sel s2line     && cap s2line 30 --mission=story_02 --beat=thinned --auto=story --invuln --tough --trcam=2:low:24 $SM
# --- the death beat ---
sel midfight   && cap midfight 8 --debug-scene=tr6_midfight --nohud --nocomms --cklook=0,-6 --realkeys=LMB@0.5+3
echo ALL DONE
