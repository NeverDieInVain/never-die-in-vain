#!/usr/bin/env bash
# BETA-BASH tests (the card game at the iso base's rec-room card table: scripts/lounge_beta_bash.gd, run by
# scripts/iso_net_tests.gd).
#
#   tools/beta_bash_test.sh [-m sim|solo|net] [-n games] [-o outdir]
#
#   sim   N bot-vs-bot games straight through the rules (BB SIM lines, BB SIM RESULT: PASS/FAIL)
#   solo  sit at the rec room's card table, the menu, a game vs the bot,
#         a sortie primed mid-game pauses it, resumed and finished (BB SOLO RESULT)
#   net   two processes (port 7797, or PORT=n): both sit at the table, the host challenges, the
#         client accepts, a whole game through the net layer with scripted moves and simulated
#         internet latency (--netsim); both must report the same winner and final seq (BB NET RESULT)
#
# Always headless and muted, test saves only. Never kills Godot by image name: only its own PIDs.

G="${G:-$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE=sim
N=200
OUT=""
while getopts "m:n:o:" o; do
	case $o in
		m) MODE=$OPTARG ;;
		n) N=$OPTARG ;;
		o) OUT=$OPTARG ;;
		*) sed -n 2,14p "$0"; exit 1 ;;
	esac
done
OUT="${OUT:-$ROOT/recordings/beta_bash_$(date +%Y%m%d_%H%M%S)}"
mkdir -p "$OUT"
HL="--headless --audio-driver Dummy"
PORTARG=""
[ -n "$PORT" ] && PORTARG="--port=$PORT"

case $MODE in
	sim)
		timeout 300 "$G" $HL --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-bb=sim:"$OUT" --bb-sim="$N" < /dev/null > "$OUT/sim.log" 2>&1
		grep -E "SCRIPT ERROR|BB SIM (RESULT|attacks)" "$OUT/sim.log"
		grep -q "BB SIM RESULT: PASS" "$OUT/sim.log" && ! grep -q "SCRIPT ERROR" "$OUT/sim.log"
		exit $?
		;;
	solo)
		timeout 400 "$G" $HL --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-bb=solo:"$OUT" < /dev/null > "$OUT/solo.log" 2>&1
		grep -E "SCRIPT ERROR|BB (PRIMED|RESUMED|SOLO|RESULT)" "$OUT/solo.log"
		grep -q "BB SOLO RESULT: PASS" "$OUT/solo.log" && grep -q "BB PRIMED: .*PASS" "$OUT/solo.log" && ! grep -q "SCRIPT ERROR" "$OUT/solo.log"
		exit $?
		;;
	net)
		NS="--netsim=150,40,0"
		timeout 330 "$G" $HL --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-bb=host:"$OUT" $NS $PORTARG < /dev/null > "$OUT/host.log" 2>&1 &
		HOST=$!
		sleep 2
		timeout 330 "$G" $HL --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-bb=client:"$OUT" $NS $PORTARG < /dev/null > "$OUT/client.log" 2>&1 &
		CLIENT=$!
		wait $HOST $CLIENT 2>/dev/null
		echo "--- host"
		grep -E "SCRIPT ERROR|BB (HOST|NET|RESULT)" "$OUT/host.log"
		echo "--- client"
		grep -E "SCRIPT ERROR|BB (CLIENT|NET|RESULT)" "$OUT/client.log"
		H=$(grep -o "BB NET RESULT host: PASS  winner=[^ ]* seq=[0-9]*" "$OUT/host.log" | sed 's/.*winner=//')
		C=$(grep -o "BB NET RESULT client: PASS  winner=[^ ]* seq=[0-9]*" "$OUT/client.log" | sed 's/.*winner=//')
		if [ -n "$H" ] && [ "$H" = "$C" ] && ! grep -q "SCRIPT ERROR" "$OUT/host.log" "$OUT/client.log"; then
			echo "BB NET TEST: PASS (both: winner=$H)"
			exit 0
		fi
		echo "BB NET TEST: FAIL (host: '$H', client: '$C')"
		exit 1
		;;
esac
