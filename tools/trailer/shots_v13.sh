#!/usr/bin/env bash
# Trailer v13 captures (docs/trailer_plan_v13.md): the v6-v12 rules (one Movie Maker run at a time, each quits itself,
# --audio-driver Dummy, --position 1900,600 with the user args after --, test saves, 1080p60, the k89 Kagerou, the game's
# radio bus muted). v13, the Developer's notes on v12:
#   - 0:49, 02's laser death with the NEW laser kill (scripts/laser_kill.gd: the hole burned through, then the burn or
#     the blast): --lk=blast|burn --lk-spot=cockpit forces it (--lklog prints LASERKILL lines);
#   - the HARD DASH after the drop (tr13_dash: an ACE dashing across to a Grappler-class and cutting as it arrives);
#   - a real dual-sword 360 (tr13_spin: your own Q+E spin, both swords out: round twice), filmed from outside with
#     --trshowme (a --trcam=me camera that shows your machine; trailer-only flag in main.gd).
#   bash tools/trailer/shots_v13.sh <out_dir> [shot ...]        (no shots: all of them)
# Run a copy (bash reads the script as it goes); TRAILER_HERE=<repo> for a copy run from elsewhere.
here="${TRAILER_HERE:-$(cd "$(dirname "$0")/../.." && pwd)}"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture_v4.sh" "$out" "$@"; }
SM="--trsmooth=0.3"
# --- 0:49: the new laser kill on 02 (lased over the ceiling), the side as v12's lasedx2, and closer ---
LZ="--debug-scene=tr9_lased --wing-climb=2@1.5,1@3 --lk-spot=cockpit --lklog"
sel lkblast    && cap lkblast 16 $LZ --lk=blast --trcam=2:side:80 --trlook=0,20,0 $SM
sel lkblast2   && cap lkblast2 16 $LZ --lk=blast --trcam=2:side:45 --trlook=0,10,0 $SM
sel lkburn     && cap lkburn 16 $LZ --lk=burn --trcam=2:side:80 --trlook=0,20,0 $SM
sel lkburn2    && cap lkburn2 16 $LZ --lk=burn --trcam=2:side:45 --trlook=0,10,0 $SM
# --- the dual-sword 360: yours, Q+E with both swords out (round twice), from outside ---
SPK="--realkeys=Q@2.0+0.2,E@2.02+0.2,Q@5.0+0.2,E@5.02+0.2,Q@8.0+0.2,E@8.02+0.2"
sel spin360    && cap spin360 11 --debug-scene=tr13_spin --nohud --nocomms --trshowme --trcam=me:orbit:32:7 $SPK
sel spin360fix && cap spin360fix 11 --debug-scene=tr13_spin --nohud --nocomms --trshowme --trcam=me:flyby:30:-12 $SPK
# --- the hard dash into a cut (an ACE) ---
sel dashside   && cap dashside 20 --debug-scene=tr13_dash --wingdodgelog --meleelog --trcam=2:side:60 $SM
sel dashchase  && cap dashchase 20 --debug-scene=tr13_dash --wingdodgelog --meleelog --trcam=2:chase:34:7 $SM
echo ALL DONE
