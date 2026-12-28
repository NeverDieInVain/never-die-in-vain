#!/usr/bin/env bash
# XINBA'S MOD, BUILT IN: his guns fired in a sortie, headless, on test accounts (tools/xinba_weapons.gd says how a case is written).
#   tools/xinba_weapons.sh [name=cases ...]     (none: the set below)
# One line a run: PASS/FAIL, script errors (his own one at boot is expected). Logs: recordings/xinba_weapons/<name>.log
cd "$(dirname "$0")/.."
source tools/godot_path.sh
OUT=recordings/xinba_weapons; mkdir -p "$OUT"
SET=("$@")
[ ${#SET[@]} = 0 ] && SET=(
	"one=su47e/a97+a97m2b/a97+a97m2b;su47e/type87v3+amws21/type87v3+amws21;su47e/j11ac+j36ac/j11ac+j36ac;su47e/gws9+type82/gws9+type82;su47e/yf23ac+amws120/yf23ac+amws120"
	"two=su47e/t87s;su47e/amws21s;su47e/jf120;su47e/oth1200/secs=10/rl=12;su47e/rail99/secs=8/rl=12;su47e/j36l+type82"
	"mk57=su47e/mk57/mk=0;su47e/mk57/mk=4;su47e/mk57/mk=8"
	"ammo=su47e/type82+type82/type82+type82/ammo=HE;su47e/type82+type82/type82+type82/ammo=CAN;su47e/jf120/ammo=HE;su47e/jf120/ammo=CAN;su47e/amws120+amws120/ammo=CAN"
	"up=j20/type82+gws9/type82+gws9/up=type82:damage:damage:cadence:magazine;f47/amws21+type82/amws21+type82;j20/type82+type82/up=type82:accuracy:accuracy;su47e/type82+a97/type82+a97/auto=1"
)
bad=0
for s in "${SET[@]}"; do
	log="$OUT/${s%%=*}.log"
	timeout 900 "$G" --headless --fixed-fps 60 --audio-driver Dummy --path . res://tools/xinba_weapons.tscn -- --xinba=on --special-log "--xb-cases=${s#*=}" > "$log" 2>&1
	code=$?; n=$(grep -cE 'SCRIPT ERROR|Parse Error' "$log"); r=$(grep -E '^XBW (PASS|FAIL:)' "$log" | tail -1)
	[ "$n" -le 1 ] && [[ "$r" == "XBW PASS" ]] || bad=1
	echo "${s%%=*}  exit=$code  script errors=$n  ${r:-no result}"
done
exit $bad
