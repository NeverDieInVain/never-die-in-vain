#!/usr/bin/env bash
# Trailer v8 captures (docs/trailer_plan_v8.md): the v6 rules (one Movie Maker run at a time, each quits itself,
# --audio-driver Dummy, --position 1900,600, test saves, 1080p60, the k89 Kagerou, the game's radio bus muted; your
# own TSF only ever from the cockpit: the exteriors film the AI wing or a BETA with --trcam, no HUD). v8 adds the
# post-drop action: the wing's NOE burn-and-turns and spins (trailer_scenes.json tr8_flip*: the debug scenes'
# "wflip" / "wspin" triggers), yours from the seat with the real chords (Q+D, A+E, Q+E, Alt), the sword frenzy
# (an ACE with a Type-79 in each hand in a live mixed pack; yours from the seat), a Destroyer-class charge dodged,
# the rifles on the boost, and three ACE pilots in a brawl. Every other shot is v6's (shots_v6.sh / shots_v5.sh).
#   bash tools/trailer/shots_v8.sh <out_dir> [shot ...]        (no shots: all of them)
# Run a copy (bash reads the script as it goes: never edit it while it runs).
here="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; shift
ONLY=("$@")
sel() { [ ${#ONLY[@]} -eq 0 ] && return 0; for w in "${ONLY[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
cap() { bash "$here/tools/trailer/capture_v4.sh" "$out" "$@"; }
SM="--trsmooth=0.3"
FP="--nohud --nocomms"
# --- burn-and-turns (the wing over the herd, NOE) ---
sel flipchase && cap flipchase 14 --debug-scene=tr8_flip --trcam=2:chase:24:5 --trbank=0.3 $SM
sel flipfront && cap flipfront 14 --debug-scene=tr8_flip --trcam=2:front:42 $SM
sel flipside  && cap flipside 14 --debug-scene=tr8_flip --trcam=1:side:38 --trbank=0.2 $SM
sel fliptop   && cap fliptop 14 --debug-scene=tr8_flip --trcam=2:top:48 $SM
sel flipsh    && cap flipsh 14 --debug-scene=tr8_flip_shiden --trcam=3:chase:26:6 --trbank=0.3 $SM
sel bntfp     && cap bntfp 12 --debug-scene=tr8_bnt_fp $FP --cklook=0,-8 \
	--realkeys=Shift@0.3+3.6,Shift@5.0+3.4,LMB@0.5+11,Q@1.4+0.35,D@1.4+0.35,A@3.6+0.35,E@3.6+0.35,D@5.2+1.4,E@5.5+1.0,Q@7.2+0.25,E@7.22+0.25,A@8.5+0.5,Alt@8.6,D@9.5+0.5,Alt@9.6,A@10.4+1.2,Q@10.6+1.0
# --- the sword frenzy ---
sel frzwhip   && cap frzwhip 20 --debug-scene=tr8_frenzy --trcam=2:whip:22:6 --trshake=0.6
sel frzshld   && cap frzshld 20 --debug-scene=tr8_frenzy --trcam=2:shoulder:11 $SM
sel frzlow    && cap frzlow 20 --debug-scene=tr8_frenzy_red --trcam=2:low:16 $SM
sel frzside   && cap frzside 20 --debug-scene=tr8_frenzy_red --trcam=2:side:30 $SM
sel swordfp   && cap swordfp 10 --debug-scene=tr8_sword_fp $FP --cklook=0,-10 \
	--realkeys=LMB@0.4+0.35,LMB@1.0+0.35,LMB@1.6+0.35,Q@2.3+0.2,E@2.32+0.2,LMB@3.4+0.35,LMB@4.0+0.35,W@4.4+1.5,LMB@4.7+0.35,LMB@5.3+0.35,Q@6.2+0.2,E@6.22+0.2,LMB@7.3+0.35,LMB@7.9+0.35,LMB@8.5+0.35 \
	--rk-pan=-40:0.45:0.7,40:1.05:1.3,0/-40:1.65:1.9,40:3.45:3.7,-40:4.05:4.3,0/40:4.75:5.0,-40:5.35:5.6,40:7.35:7.6,-40:7.95:8.2,0/-40:8.55:8.8
# --- dodges and guns ---
sel ddside    && cap ddside 14 --debug-scene=tr8_ddodge --trcam=2:side:40 $SM
sel ddchase   && cap ddchase 14 --debug-scene=tr8_ddodge --trcam=2:chase:30:8 $SM
sel ddfp      && cap ddfp 10 --debug-scene=tr8_ddodge_fp $FP --cklook=0,-2 \
	--realkeys=D@2.95+0.4,Alt@3.0,A@4.35+0.4,Alt@4.4,D@5.95+0.4,Alt@6.0,A@7.55+0.4,Alt@7.6,LMB@0.5+9
sel gunfp     && cap gunfp 10 --debug-scene=tr8_gunboost_fp $FP --cklook=0,-14 --rk-aim=-14 \
	--realkeys=Shift@0.5+3.5,Shift@5.5+3.5,W@0.3+9.5,D@0.5+4,A@5.0+4,LMB@0.4+9.5
# --- ACE pilots in a brawl (quick-dashes, rotation burns) ---
sel acewhip   && cap acewhip 16 --debug-scene=tr8_acebrawl --trcam=2:whip:26:5 --trshake=0.6
sel aceshld   && cap aceshld 16 --debug-scene=tr8_acebrawl --trcam=3:shoulder:12 $SM
sel acelow    && cap acelow 16 --debug-scene=tr8_acebrawl_guard --trcam=1:low:20 $SM
echo ALL DONE
