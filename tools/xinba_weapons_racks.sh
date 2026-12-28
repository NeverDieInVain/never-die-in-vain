#!/usr/bin/env bash
# XINBA'S MOD, BUILT IN: his racks fired in a sortie, headless, on test accounts (tools/xinba_weapons_racks.gd).
#   tools/xinba_weapons_racks.sh [name=cases ...]     Logs: recordings/xinba_weapons/<name>.log
cd "$(dirname "$0")/.."
source tools/godot_path.sh
OUT=recordings/xinba_weapons; mkdir -p "$OUT"
SET=("$@")
[ ${#SET[@]} = 0 ] && SET=(
	"racks_light=su47e/pod16;f15/mltms18;t94p3/pod16/none=1;f5/pod16/none=1"
	"racks_heavy=su47e/r376m/at=fort/range=900;f47/aim54cpp/at=heavy/range=900;t94/phenix/at=tank/range=400/ring=1;f14/phenix/at=fort/range=900"
	"racks_own=su30t4/built-in/at=tank/range=400;bmpt/built-in/at=fort/range=900"
)
bad=0
for s in "${SET[@]}"; do
	log="$OUT/${s%%=*}.log"
	timeout 900 "$G" --headless --fixed-fps 60 --audio-driver Dummy --path . res://tools/xinba_weapons_racks.tscn -- --xinba=on --xinba-lids --pod-log --special-log "--xb-cases=${s#*=}" > "$log" 2>&1
	code=$?; n=$(grep -cE 'SCRIPT ERROR|Parse Error' "$log"); r=$(grep -E '^XBW (PASS|FAIL:)' "$log" | tail -1)
	[ "$n" -le 1 ] && [[ "$r" == "XBW PASS" ]] || bad=1
	echo "${s%%=*}  exit=$code  script errors=$n  ${r:-no result}"
done
exit $bad
