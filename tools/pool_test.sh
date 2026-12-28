#!/usr/bin/env bash
# 8-BALL POOL tests (the rec-room pool table: scripts/pool_game.gd, pool_rules.gd, pool_table.gd).
#
#   tools/pool_test.sh [-m sim|solo|net|shot] [-n games] [-o outdir]
#
#   sim   N bot-vs-bot games of 1v1 and N of 2v2 straight through the rules: every game ends, the
#         rules' invariants hold after every shot, fouls counted, and every game re-simulated from its
#         seed and shot log (and from a wire-encoded state) with matching checksums (POOL SIM RESULT)
#   solo  the lounge: the menu, a 1v1 vs a bot through the table (the mouse, ball in hand), a sortie
#         primed mid-game pauses it, resumed and finished; then a 2v2 with a bot partner (POOL SOLO)
#   net   two processes (port 7798, or PORT=n): the host opens a 2v2, invites the client (team B),
#         bots in the other seats; a whole game through the net layer with scripted shots and
#         simulated internet latency (--netsim); both must end on the same winner, seq and checksum
#         with no desync (POOL NET RESULT)
#   shot  WINDOWED (under 60 s, quits itself): the menu and a game mid-play -> lounge_pool_*.png
#
# Headless and muted (shot: windowed, muted), test saves only. Never kills Godot by image name.
# The pool table: the original hub's (the default lobby, on its east mat since 2026-10-16); LOBBY=h3c runs the lobby build's.

G="${G:-$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE=sim
N=40
OUT=""
while getopts "m:n:o:" o; do
	case $o in
		m) MODE=$OPTARG ;;
		n) N=$OPTARG ;;
		o) OUT=$OPTARG ;;
		*) sed -n 2,18p "$0"; exit 1 ;;
	esac
done
OUT="${OUT:-$ROOT/recordings/pool_$(date +%Y%m%d_%H%M%S)}"
mkdir -p "$OUT"
HL="--headless --audio-driver Dummy"
PORTARG=""
LOBBYARG=""
[ -n "$LOBBY" ] && LOBBYARG="--lobby=$LOBBY"
[ -n "$PORT" ] && PORTARG="--port=$PORT"

case $MODE in
	sim)
		timeout 600 "$G" $HL --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-pool=sim:"$OUT" --pool-sim="$N" < /dev/null > "$OUT/sim.log" 2>&1
		grep -E "SCRIPT ERROR|POOL SIM (RESULT|fouls|endings|perf)|ERROR:" "$OUT/sim.log"
		grep -q "POOL SIM RESULT: PASS" "$OUT/sim.log" && ! grep -q "SCRIPT ERROR" "$OUT/sim.log"
		exit $?
		;;
	solo)
		timeout 900 "$G" $HL --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-pool=solo:"$OUT" < /dev/null > "$OUT/solo.log" 2>&1
		grep -E "SCRIPT ERROR|POOL (PRIMED|RESUMED|SOLO|RESULT|MOUSE)" "$OUT/solo.log"
		grep -q "POOL SOLO 1v1 RESULT: PASS" "$OUT/solo.log" && grep -q "POOL SOLO 2v2 RESULT: PASS" "$OUT/solo.log" && grep -q "POOL PRIMED: .*PASS" "$OUT/solo.log" && ! grep -q "SCRIPT ERROR" "$OUT/solo.log"
		exit $?
		;;
	net)
		NS="--netsim=150,40,0"
		timeout 960 "$G" $HL --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-pool=host:"$OUT" $NS $PORTARG < /dev/null > "$OUT/host.log" 2>&1 &
		HOST=$!
		sleep 2
		timeout 960 "$G" $HL --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-pool=client:"$OUT" $NS $PORTARG < /dev/null > "$OUT/client.log" 2>&1 &
		CLIENT=$!
		wait $HOST $CLIENT 2>/dev/null
		echo "--- host"
		grep -E "SCRIPT ERROR|POOL (HOST|NET|RESULT|DESYNC)" "$OUT/host.log"
		echo "--- client"
		grep -E "SCRIPT ERROR|POOL (CLIENT|NET|RESULT|DESYNC)" "$OUT/client.log"
		H=$(grep -o "POOL NET RESULT host: PASS  winner=[^ ]* seq=[0-9]* sum=[-0-9]* desyncs=0" "$OUT/host.log" | sed 's/.*winner=//;s/ desyncs=0//')
		C=$(grep -o "POOL NET RESULT client: PASS  winner=[^ ]* seq=[0-9]* sum=[-0-9]* desyncs=0" "$OUT/client.log" | sed 's/.*winner=//;s/ desyncs=0//')
		if [ -n "$H" ] && [ "$H" = "$C" ] && ! grep -q "SCRIPT ERROR" "$OUT/host.log" "$OUT/client.log"; then
			echo "POOL NET TEST: PASS (both: winner=$H)"
			exit 0
		fi
		echo "POOL NET TEST: FAIL (host: '$H', client: '$C')"
		exit 1
		;;
	shot)
		timeout 60 "$G" --audio-driver Dummy --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-pool=shot:"$OUT" < /dev/null > "$OUT/shot.log" 2>&1
		grep -E "SCRIPT ERROR|^shot " "$OUT/shot.log"
		ls "$OUT"/lounge_pool_*.png
		;;
esac
