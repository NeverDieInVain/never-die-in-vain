#!/usr/bin/env bash
# Damaged game files (NDIV-AQ): FIREFLIES' funeral runs to its end without the models that can't be read, and the main menu
# says the files are damaged. Headless, about a minute; three Godots at once. Prints PASS / FAIL lines, exit 1 on a FAIL.
#   tools/damaged_files_test.sh
# The editor's engine can't show the crash itself (it reports a call on null as a SCRIPT ERROR; the exported game closes): no
# script error here is the check.
cd "$(dirname "$0")/.."
source tools/godot_path.sh
OUT="recordings/damaged_files_test"; mkdir -p "$OUT"
FAILS=0
res() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "FAIL  $2"; FAILS=$((FAILS + 1)); fi; }
funeral() {  # NAME, the damaged paths ("": none). Its own scene, then the menu (--menu-test: which stays open); 2200 frames, 110 s of game time.
	timeout 150 "$G" --headless --audio-driver Dummy --fixed-fps 20 --quit-after 2200 --path . res://funeral.tscn -- --funeral-prep --menu-test=none --damaged-files="$2" > "$OUT/$1.log" 2>&1
	echo "exit $?" >> "$OUT/$1.log"
}
funeral none "" &
funeral player "assets/funeral/,drill_rifle,props/funeral_,lectern,UAL_Drill" &
funeral all "assets/funeral/,drill_rifle,props/funeral_,lectern,UAL_Drill,assets/pilots/set4/,UAL1_Standard,hats/" &
timeout 100 "$G" --headless --audio-driver Dummy --path . -s tools/damaged_files_test.gd -- --damaged-test > "$OUT/pack.log" 2>&1 &
wait
grep "^DAMAGED " "$OUT/pack.log" | sed 's/^DAMAGED //'
[ "$(grep -c '^DAMAGED PASS' "$OUT/pack.log")" = 6 ]; res $? "a really damaged pack (6 checks)"
for n in none player all; do
	l="$OUT/$n.log"
	e=$(grep -cE "SCRIPT ERROR|Parse Error" "$l")
	[ "$e" = 0 ]; res $? "$n: no script errors ($e)"
	grep -q "FUNERAL 3D volley 3" "$l" && grep -q "Story.funeral_done reached" "$l"; res $? "$n: the funeral runs to its end"
	if [ $n = none ]; then ! grep -q "MENU notice.*files are damaged" "$l"; res $? "$n: no notice"
	else grep -q "MENU notice.*files are damaged" "$l"; res $? "$n: the menu's notice is set"; fi
done
echo "DAMAGED FILES: $([ $FAILS = 0 ] && echo PASS || echo "FAIL ($FAILS)")   logs: $OUT"
[ $FAILS = 0 ]
