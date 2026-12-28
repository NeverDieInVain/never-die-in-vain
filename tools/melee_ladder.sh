#!/usr/bin/env bash
# Melee AI rank tests (2026-10-18): each CQB AI scene run N times headless for S seconds of fight
# (--melee-test: MeleeAI ends it, a MELEEEND line per pilot), the lines collected in <out>/<scene>.txt.
#   bash tools/melee_ladder.sh <out_dir> <runs> <seconds> <scene id>...
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
source "$here/tools/godot_path.sh"
out="$1"; runs="$2"; secs="$3"; shift 3
mkdir -p "$out"
for sc in "$@"; do
	: > "$out/$sc.txt"
	for i in $(seq 1 "$runs"); do
		timeout 900 "$G" --headless --path "$here" --fixed-fps 60 -- --debug-scene="$sc" --melee-test="$secs" < /dev/null > "$out/$sc.$i.log" 2>&1
		if grep -q "SCRIPT ERROR" "$out/$sc.$i.log"; then echo "$sc run $i: SCRIPT ERROR" >> "$out/$sc.txt"; fi
		grep "^MELEEEND" "$out/$sc.$i.log" | sed "s/^/run $i /" >> "$out/$sc.txt"
	done
	echo "== $sc"; cat "$out/$sc.txt"
done
