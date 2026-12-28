#!/usr/bin/env bash
# XINBA'S MOD, BUILT IN: every check left on 2026-12-27, one after another (one Godot at a time; the co-op ones are a pair).
#   tools/xinba_owed.sh [name ...]     (none: all, in this order). Logs and summary.txt: recordings/xinba_owed/
cd "$(dirname "$0")/.."
source tools/godot_path.sh
O=recordings/xinba_owed; mkdir -p "$O"; W=recordings/xinba_weapons; mkdir -p "$W"
H=(--headless --audio-driver Dummy --path .); F=(--headless --fixed-fps 60 --audio-driver Dummy --path .)
job() {
	case "$1" in
	parse) timeout 600 "$G" --headless --path . -s tools/parse_check.gd -- scripts/*.gd scripts/xinba/*.gd scripts/xinba/*/*.gd scripts/custom_missions/*.gd tools/xinba*.gd;;
	on|off) timeout 400 "$G" "${H[@]}" res://tools/xinba_check.tscn -- --xinba=$1;;
	machines) LOG=recheck tools/xinba_machines.sh abilities supercruise,j36_land,blades,bmpt,phase3;;
	hangar) timeout 300 "$G" "${H[@]}" res://tools/xinba_weapons_hangar.tscn -- --xinba=on;;
	close) timeout 600 "$G" "${F[@]}" res://tools/xinba_weapons_close.tscn -- --xinba=on --swordlog "--xb-cases=su47e/blade;f5/blade";;
	guns) timeout 900 "$G" "${F[@]}" res://tools/xinba_weapons.tscn -- --xinba=on --special-log "--xb-cases=j36/j36l+type82;su47e/type82+a97/type82+a97/auto=1";;
	racks_own) tools/xinba_weapons_racks.sh "racks_own=bmpt/built-in/at=fort/range=900/pin=1";;
	racks_heavy) tools/xinba_weapons_racks.sh "racks_heavy=su47e/r376m/at=fort/range=900/pin=1;f47/aim54cpp/at=heavy/range=900/pin=1;f14/phenix/at=fort/range=900/pin=1";;
	racks_free) tools/xinba_weapons_racks.sh "racks_free=su47e/pod16/nolock=1/range=500;f15/mltms18/nolock=1/range=400";;
	fixes) XB_TIMEOUT=300 tools/xinba_board.sh fixes 1920x1080;;
	custom) timeout 400 "$G" "${F[@]}" res://tools/xinba_custom.tscn -- --xinba=on;;
	pages) XB_TIMEOUT=580 tools/xinba_board.sh pages 1920x1080;;
	brief) XB_TIMEOUT=200 tools/xinba_board.sh brief 1920x1080;;
	sortie_zh) XB_NAME=sortie_zh XB_TIMEOUT=300 tools/xinba_board.sh sortie 2560x1440 --xb-lang=zh --xb-tsf=bmpt;;
	mix1|mix2|leave|j20|tacmp|paywin|paykia|payrange) bash tools/xinba_coop_set.sh "$1";;
	esac
}
ALL=(parse on off machines hangar close guns racks_own racks_heavy racks_free fixes custom payrange paywin paykia mix1 mix2 leave j20 tacmp pages brief sortie_zh)
[ $# = 0 ] || ALL=("$@")
for n in "${ALL[@]}"; do
	t=$SECONDS; job "$n" > "$O/$n.log" 2>&1; c=$?
	line="$n  exit=$c  $((SECONDS - t)) s  script errors=$(grep -c 'SCRIPT ERROR' "$O/$n.log")  $(grep -E '(PASS|FAIL|SUMMARY)' "$O/$n.log" | tail -1 | cut -c1-200)"
	echo "$line"; echo "$line" >> "$O/summary.txt"
done
echo "OWED DONE"
