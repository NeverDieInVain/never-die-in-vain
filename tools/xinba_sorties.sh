#!/usr/bin/env bash
# XINBA'S MOD, BUILT IN: real sorties with it on (tools/xinba_sortie.gd), headless, test accounts, one after another.
#   tools/xinba_sorties.sh [scene:tsf ...]     (none: the set below)
# One line each: PASS/FAIL, script errors. Logs: recordings/xinba_sorties/.
cd "$(dirname "$0")/.."
source tools/godot_path.sh
OUT=recordings/xinba_sorties; mkdir -p "$OUT"
SET=("$@"); [ ${#SET[@]} = 0 ] && SET=(play_seawall:su47e fort_duel:t94p3 heavy_laser:su37ub gun_range_beta:yf23 play_hive_horde:bmpt tank_run:j20)
bad=0
for s in "${SET[@]}"; do
	id="${s%%:*}"; tsf="${s##*:}"; log="$OUT/$id-$tsf.log"
	timeout 240 "$G" --headless --audio-driver Dummy --path . res://tools/xinba_sortie.tscn -- --xinba=on --debug-scene="$id" --xb-tsf="$tsf" --xb-secs=20 > "$log" 2>&1
	code=$?; n=$(grep -cE 'SCRIPT ERROR|Parse Error' "$log"); r=$(grep -E '^XBSORTIE (PASS|FAIL:)' "$log" | tail -1)
	[ "$n" = 0 ] && [[ "$r" == "XBSORTIE PASS" ]] || bad=1
	echo "$id $tsf  exit=$code  script errors=$n  ${r:-no result}"
done
exit $bad
