#!/usr/bin/env bash
# The TSF decals' checks, headless, test saves only: tools/decals/test.sh
# (scripts/livery.gd as it was before 0.7.6's decals, from git, is read beside the new one: old codes and saves the same.)
cd "$(dirname "$0")/../.."
source tools/godot_path.sh
OUT="${OUT:-recordings/decals}"
mkdir -p "$OUT"
git show 2e00016e0:scripts/livery.gd | tr -d '\r' > "$OUT/livery_before.txt"
timeout 170 "$G" --headless --render-thread safe --audio-driver Dummy --path . res://tools/decals/test_decals.tscn -- --old-livery="$PWD/$OUT/livery_before.txt" > "$OUT/test.log" 2>&1
grep -E "^DECAL TEST|SCRIPT ERROR|Parse Error" "$OUT/test.log"
grep -q "^DECAL TEST: PASS" "$OUT/test.log" && ! grep -q "SCRIPT ERROR" "$OUT/test.log"
