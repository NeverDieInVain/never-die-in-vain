#!/usr/bin/env bash
# A guest whose connection to the host drops gets back in by itself (scripts/rejoin.gd): two copies on this PC, headless,
# localhost only, test saves only.
#
#   tools/rejoin/run.sh CASE [outdir]     cases below; "all" runs every one, one after another
#   WINDOWED=1: the guest in a muted window, with pictures in the outdir
#
# (--load-link=off: else a line cut in the first 90 s of a sortie is waited for up to 120 s: Net.LOAD_TIMEOUT_MS)
# The line runs through rig.py, which goes dead while a file exists: no goodbye, as when a connection drops.
cd "$(dirname "$0")/../.." || exit 1
source tools/godot_path.sh
CASE="${1:-all}"
OUT="${2:-recordings/rejoin/$(date +%Y%m%d_%H%M%S)}"
if [ "$CASE" = all ]; then
	bad=0
	for c in sortie_direct sortie_list lobby cancel other leave kick badpw newpw closed closed_sortie stall limit crash crash_list hangup slots ghost relay; do
		bash "$0" $c "$OUT/$c" | grep -E "^REJOIN TEST" || bad=1
	done
	exit $bad
fi
mkdir -p "$OUT"
N=$(( $(cksum <<< "$CASE" | cut -d' ' -f1) % 90 * 20 ))
HP=$((21000 + N)) GP=$((21004 + N)) LP=$((21008 + N)) RP=$((21012 + N))  # the host, the guest's end, the list, the list behind it
CUT="$(cygpath -m "$PWD")/$OUT/cut"
case $OUT in /*|?:*) CUT="$(cygpath -m "$OUT")/cut" ;; esac
rm -f "$CUT"
PIDS=()
stop() { for p in "${PIDS[@]}"; do taskkill //PID "$(cat "/proc/$p/winpid" 2>/dev/null || echo "$p")" //T //F > /dev/null 2>&1; done; }
trap stop EXIT
LIST="" H="" X="" HC=$CASE PACE=1
case $CASE in
	sortie_list|other|leave|crash_list) LIST=1; [ "$CASE" = crash_list ] && HC=crash && PACE=0.1 ;;
	relay) LIST=1; HC=sortie_relay; X="--no-direct" ;;
	lobby) H="--host-password=sesame"; X="--rt-pw=sesame" ;;
	newpw) H="--host-password=sesame"; X="--rt-pw=sesame"; PACE=0.5 ;;
	badpw) H="--host-password=sesame"; X="--rt-pw=wrong" ;;
	limit) PACE=0.02 ;;
	ghost) PACE=0.1 ;;
	crash|hangup) PACE=0.05 ;;
esac
if [ -n "$LIST" ]; then
	T=""
	[ "$CASE" = relay ] && mkdir -p "$OUT/turn/node_modules/node-turn" && cp tools/rejoin/turn.js "$OUT/turn/node_modules/node-turn/index.js" && T="nat symmetric turn=$OUT/turn"
	REJOIN_CUT="$CUT" node tools/master_server/local.mjs $RP $T > "$OUT/list.log" 2>&1 & PIDS+=($!)
	H="$H --master=http://127.0.0.1:$LP"; X="$X --rt-list --master=http://127.0.0.1:$LP"
	[ "$CASE" = relay ] && S="--stun=127.0.0.1:$((RP + 1)),127.0.0.1:$((RP + 2))" && H="$H $S" && X="$X $S"
	python tools/rejoin/rig.py $GP $HP "$CUT" $LP $RP > "$OUT/rig.log" 2>&1 & PIDS+=($!)
else
	python tools/rejoin/rig.py $GP $HP "$CUT" > "$OUT/rig.log" 2>&1 & PIDS+=($!)
fi
sleep 1
HL="--headless --audio-driver Dummy"
GL="$HL"
[ -n "$WINDOWED" ] && GL="--audio-driver Dummy --resolution 1280x720" && X="$X --rt-shot=res://$OUT"
one() { timeout 330 "$G" $1 --path . res://tools/rejoin/test.tscn -- --tsfb-idle --load-link=off --rt-cut="$CUT" --rt-port=$GP "${@:3}" < /dev/null > "$OUT/$2.log" 2>&1; }
one "$HL" host --rt=host:$HC --port=$HP $H & W=($!)
one "$GL" guest --rt=guest:$HC --rejoin-pace=$PACE $X & W+=($!)
[ "$CASE" = slots ] && { one "$HL" guest2 --rt=guest:slots2 --rejoin-pace=0.4 $X & W+=($!); }
wait "${W[@]}"
LOGS="$OUT/host.log $OUT/guest*.log"
grep -ahE "^RT |^REJOIN|^NET the host|^NET slot|SCRIPT ERROR" $LOGS
WANT=$(ls $LOGS | wc -l)
case $CASE in crash*) WANT=1 ;; esac
OKS=$(cat $LOGS | grep -acE "^RT (host|guest) [a-z0-9_]+: PASS$")
if [ "$OKS" = "$WANT" ] && ! grep -aqE "SCRIPT ERROR" $LOGS; then echo "REJOIN TEST $CASE: PASS  ($OUT)"; else echo "REJOIN TEST $CASE: FAIL  ($OUT)"; exit 1; fi
