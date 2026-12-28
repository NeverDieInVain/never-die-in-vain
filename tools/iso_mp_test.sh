#!/usr/bin/env bash
# The iso base (the lobby players walk into) with two pilots online: ChibiLobby._mp_test and the iso games' net tests.
#
#   tools/iso_mp_test.sh [-o outdir]     (PORT=n for another port than 7797)
#
# Two processes, headless and muted, test saves only. The host (HOSTY) and the client (CLIENTO): the client's walker
# appears and comes to stand by the host, a typed line each way, the ID card, the host primes a sortie, both sit in the
# briefing room and press R, the briefing starts on both, the host scrubs it and the client stands down.
# Never kills Godot by image name: only its own PIDs.
cd "$(dirname "$0")/.."
source tools/godot_path.sh
OUT=""
while getopts "o:" o; do
	case $o in
		o) OUT=$OPTARG ;;
		*) sed -n 2,8p "$0"; exit 1 ;;
	esac
done
OUT="${OUT:-recordings/iso_mp_$(date +%Y%m%d_%H%M%S)}"
mkdir -p "$OUT"
HL="--headless --audio-driver Dummy"
PORTARG=""
[ -n "$PORT" ] && PORTARG="--port=$PORT"

timeout 150 "$G" $HL --path . res://scenes/chibi_lobby.tscn -- --mp-test=host:"$OUT" $PORTARG $HOST_EXTRA < /dev/null > "$OUT/host.log" 2>&1 &
HOST=$!
sleep 2
timeout 150 "$G" $HL --path . res://scenes/chibi_lobby.tscn -- --mp-test=client:"$OUT" $PORTARG < /dev/null > "$OUT/client.log" 2>&1 &
CLIENT=$!
wait $HOST $CLIENT 2>/dev/null
for r in host client; do
	echo "--- $r"
	grep -E "SCRIPT ERROR|^MP TEST" "$OUT/$r.log"
done
FAIL=0
for r in host client; do
	grep -q "MP TEST $r done: 0 failed" "$OUT/$r.log" || FAIL=1
done
grep -q "SCRIPT ERROR" "$OUT/host.log" "$OUT/client.log" && FAIL=1
if [ "$FAIL" = 0 ]; then echo "ISO MP TEST: PASS"; exit 0; fi
echo "ISO MP TEST: FAIL   logs: $OUT"
exit 1
