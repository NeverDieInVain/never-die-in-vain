#!/usr/bin/env bash
# Trailer v14 captures (docs/trailer_plan_v14.md): the v6-v13 rules (one Movie Maker run at a time, each quits itself,
# --audio-driver Dummy, --position 1900,600 with the user args after --, test saves, 1080p60, the game's radio bus muted).
# v14 re-shoots what shows Minato's evacuation ships (the new Blender ship: tools/blender/evac_ship.py) or a Heavy
# Laser-class beam (now the Laser-class's red, heavier: scripts/heavy_laser.gd BEAM_W / BEAM_TINT): the same commands,
# names and in-points as their versions (v9 / v10 / v12).
#   bash tools/trailer/shots_v14.sh <out_dir> [shot ...]        (no shots: all of them)
# Run a copy (bash reads the script as it goes); TRAILER_HERE=<repo> for a copy run from elsewhere.
here="${TRAILER_HERE:-$(cd "$(dirname "$0")/../.." && pwd)}"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture_v4.sh" "$out" "$@"; }
SM="--trsmooth=0.3"
COAST="--mission=refugee_evac --sortie-roll=zone:coast,start:station,town:port,threat:sea,support:guns,comp:none,exit:ships,rtb:home --sortie-seed=25 --auto=story --invuln --tough"
HL="--mission=refugee_evac --sortie-roll=zone:coast,start:station,town:port,threat:one,support:none,comp:grapplers,exit:ships,rtb:home,strain:heavy --sortie-seed=616 --sortie-grade=B --auto=story --invuln --tough --evac-events=none --beat=exit_ships_call --hl-ships-after=15"
sel minhl3     && cap minhl3 76 $HL --weather=clear,fog=0,ash=0 --evaccam=ships --evaccam-at=70,16,34
sel minquay    && cap minquay 24 $COAST --beat=exit_ships_call --evac-events=none --evaccam=muster --evaccam-at=120,35,55
sel mincrowd2  && cap mincrowd2 24 $COAST --beat=town_post --evac-events=none --evaccam=crowd --evaccam-at=24,5,30
sel ddtown     && cap ddtown 16 --debug-scene=tr9_minato_dd --trcam=2:side:55 --trlook=0,6,0 $SM
echo ALL DONE
