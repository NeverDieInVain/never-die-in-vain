#!/usr/bin/env bash
# THE GROUND SWORD STYLE's clips, end to end (the Developer 2026-11-28: "work on sword animations for all styles fighting on the
# ground, proper human analogous animations and reasonably agile"):
#   1. tools/blender/ground_sword_author.py: the authored moves (guards, steps, thrusts) -> assets/anim/ground/src/ground_sword_moves.blend
#   2. tools/blender/mocap_sword_keys.py: every source action (those, Quaternius UAL2's one-handed cuts, Mixamo's two-handed Great
#      Sword clips from animations-inbox/) -> assets/anim/ground/src/raw/<action>.json
#   3. tools/ground_sword_clips.py: trimmed, joined (a cut and its recovery), timed and marked (the chain point, the blade's live
#      span) -> assets/anim/ground/<clip>.json, what SwordGround plays.
# bash tools/ground_sword_build.sh [--no-author] [--no-raw]
set -e
cd "$(dirname "$0")/.."
B="/c/Program Files/Blender Foundation/Blender 5.2/blender.exe"
RAW=assets/anim/ground/src/raw
mkdir -p "$RAW"
if [[ " $* " != *" --no-author "* ]]; then
	timeout 900 "$B" -b -P tools/blender/ground_sword_author.py -- assets/anim/ground/src/ground_sword_moves.blend | grep -E "GROUND SWORD"
fi
if [[ " $* " != *" --no-raw "* ]]; then
	for a in guard_1h guard_2h guard_dual thrust_1h thrust_2h \
		step_l_1h step_r_1h step_b_1h step_f_1h step_l_2h step_r_2h step_b_2h step_f_2h step_l_dual step_r_dual step_b_dual step_f_dual; do
		timeout 120 "$B" -b -P tools/blender/mocap_sword_keys.py -- assets/anim/ground/src/ground_sword_moves.blend "$RAW/GS_$a.json" "GS_$a" 30 | grep MOCAP | sed "s/^/GS_$a: /"
	done
	timeout 120 "$B" -b -P tools/blender/mocap_sword_keys.py -- assets/quaternius/ual/UAL1_Standard.glb "$RAW/Sword_Attack.json" Sword_Attack 30 | grep MOCAP | sed "s/^/Sword_Attack: /"
	for a in Sword_Light_A Sword_Light_A_Rec Sword_Regular_A Sword_Regular_A_Rec Sword_Heavy_A Sword_Heavy_A_Rec; do
		timeout 120 "$B" -b -P tools/blender/mocap_sword_keys.py -- assets/quaternius/ual2/UAL2.glb "$RAW/$a.json" "$a" 30 | grep MOCAP | sed "s/^/$a: /"
	done
	for f in "Great Sword Slash" "Great Sword Slash 2" "Great Sword Slash 3" "Great Sword High Spin Attack"; do
		if [ -f "animations-inbox/$f.fbx" ]; then
			timeout 120 "$B" -b -P tools/blender/mocap_sword_keys.py -- "animations-inbox/$f.fbx" "$RAW/${f// /_}.json" - 30 | grep MOCAP | sed "s/^/$f: /"
		else
			echo "(no animations-inbox/$f.fbx: its raw keys kept as they are)"
		fi
	done
fi
[ -s tools/ground_sword_clips.py ] && python tools/ground_sword_clips.py
