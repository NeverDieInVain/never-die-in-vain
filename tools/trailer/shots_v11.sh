#!/usr/bin/env bash
# Trailer v11 captures (docs/trailer_plan_v11.md): only the shots showing the Fort-class's stinger, re-shot with the barb
# shaded as the body's resting spike (fort_tentacle.gdshader's barb mask; the cockpit death's fort_stinger_wet.gdshader).
# Same commands as shots_v10.sh (framing and timing identical); the v10 rules (one Movie Maker run at a time, each quits
# itself, --audio-driver Dummy, --position 1900,600, test saves, 1080p60, user args after --).
#   bash tools/trailer/shots_v11.sh <out_dir> [shot ...]        (no shots: all four)
# Run a copy (bash reads the script as it goes); TRAILER_HERE=<repo> for a copy run from elsewhere.
here="${TRAILER_HERE:-$(cd "$(dirname "$0")/../.." && pwd)}"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture_v4.sh" "$out" "$@"; }
SM="--trsmooth=0.3"
FP="--nohud --nocomms"
sel fortimpale && cap fortimpale 16 --debug-scene=tr9_fort_impale --trcam=2:side:60 --trlook=0,10,0 $SM
sel fortfp     && cap fortfp 10 --debug-scene=tr6_fort_fp $FP --cklook=0,-4
sel fortsword2 && cap fortsword2 12 --debug-scene=tr6_fort_sword2 $FP --cklook=0,6 --realkeys=5@0.6
sel fortdeath2 && cap fortdeath2 12 --debug-scene=tr9_fort_death_close $FP --cklook=0,10 --realkeys=LMB@0.3+9,RMB@0.3+9
echo ALL DONE
