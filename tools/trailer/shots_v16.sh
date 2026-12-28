#!/usr/bin/env bash
# Trailer v16 captures (docs/trailer_plan_v16.md): the v6-v15 rules (one Movie Maker run at a time, each quits itself,
# --audio-driver Dummy, --position 1900,600 with the user args after --, test saves, 1080p60, the game's radio bus muted).
# v16, the Developer on v15: cut the civilians in the street and the briefing-room sit; in their place "machines getting
# ready": PROLOGUE II's Hangar Four (the FIREFLIES prologue's hangar start: scripts/hangar_base.gd): the flight in its bays,
# hatches open and lifts down, the crew at their feet, the rookies riding up and boarding, the doors rolling open, the column
# walking out onto the pad. Filmed with the hangar's own capture cameras (--basecam=bays | high | door | apron | rookie:<cs>
# | tour: each 10 s in turn).
#   bash tools/trailer/shots_v16.sh <out_dir> [shot ...]        (no shots: all of them)
# Run a copy (bash reads the script as it goes); TRAILER_HERE=<repo> for a copy run from elsewhere.
here="${TRAILER_HERE:-$(cd "$(dirname "$0")/../.." && pwd)}"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture_v4.sh" "$out" "$@"; }
HG="--mission=tutorial_02 --auto=story --invuln --chase --nohud --nocomms"
sel hgtour     && cap hgtour 50 $HG --basecam=tour
sel hgbays     && cap hgbays 40 $HG --basecam=bays
# (--basecam=rookie:S2 was tried: the camera sat inside the hangar wall; not used)
sel hgdoor     && cap hgdoor 60 $HG --basecam=door
echo ALL DONE
