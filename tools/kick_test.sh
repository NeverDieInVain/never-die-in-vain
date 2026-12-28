#!/usr/bin/env bash
# The host's KICK (scripts/net_panel.gd, Net.kick; scripts/kick_test.gd), two copies on this PC, test saves only.
#
#   tools/kick_test.sh [-o outdir]     (PORT=n for another port than 7871; WINDOWED=1: windows and pictures, muted,
#                                   and the first press a real mouse click: headless has no window to click in)
#
# The base: the guest joins, the host presses KICK (asks SURE?, lapses, pressed twice), the guest lands on the menu with the
# reason and is turned away when it joins again. Then the same in a co-op sortie. Kills nothing but its own runs (timeouts).
cd "$(dirname "$0")/.."
source tools/godot_path.sh
OUT=""
while getopts "o:" o; do case $o in o) OUT=$OPTARG ;; *) sed -n 2,8p "$0"; exit 1 ;; esac; done
OUT="${OUT:-recordings/kick_$(date +%Y%m%d_%H%M%S)}"
mkdir -p "$OUT"
PORT="${PORT:-7871}"
HL="--headless --render-thread safe --audio-driver Dummy"
SHOT=""
[ -n "$WINDOWED" ] && HL="--audio-driver Dummy --resolution 1280x720" && SHOT="--kick-shot=$OUT"
run() { timeout 150 "$G" $HL --path . res://scenes/chibi_lobby.tscn -- --kick-test=$1 --port=$PORT --menu-test=$OUT $SHOT < /dev/null > "$OUT/$1.log" 2>&1; }
run host & H=$!
run client & C=$!
wait $H $C
[ -n "$BASE_ONLY" ] || HEADLESS=$([ -n "$WINDOWED" ] || echo 1) bash tools/mp_test.sh -t 70 -a cruise -p $((PORT + 10)) -x --kick-test=sortie -y "--kick-test=sortie $SHOT" -o "$OUT/sortie" > "$OUT/sortie.txt" 2>&1
LOGS="$OUT/host.log $OUT/client.log"
N=2
[ -n "$BASE_ONLY" ] || { LOGS="$LOGS $OUT/sortie/host.log $OUT/sortie/client.log"; N=4; }
grep -hE "^KICK TEST|SCRIPT ERROR" $LOGS
OKS=$(cat $LOGS | grep -cE "^KICK TEST [a-z-]+: PASS")
if [ "$OKS" = $N ] && ! grep -qE "SCRIPT ERROR" $LOGS; then echo "KICK TEST: PASS  ($OUT)"; else echo "KICK TEST: FAIL  ($OUT)"; exit 1; fi
