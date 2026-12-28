#!/usr/bin/env bash
# Local multiplayer test: a host and one client on this machine, both on the same autopilot,
# straight into the mission (no lounge), both logging --prof and --netstats.
#
#   tools/mp_test.sh [-t secs] [-a auto] [-n lag,jitter,loss] [-s shot_times] [-o outdir]
#
#   -t  how long to run (default 60); both games are told to --quit then, and are killed
#       (by their own PIDs only) a few seconds later if still running
#   -a  autopilot for both (default full; e.g. cruise, brawl)
#   -n  --netsim for the CLIENT (e.g. 150,30,2): it delays its outgoing and incoming messages
#       by lag/2 + jitter each way, so the round trip is ~lag
#   -s  client screenshot times in mission seconds (default 20,40) -> outdir/shots/
#   -o  output folder (default recordings/mp_<time>)
#   -x  extra arguments for the CLIENT (e.g. "--chase" to see the BETA from outside)
#   -p  port (default 7777; use another to run two tests at once)
#   -c  number of clients (default 1; up to 3). Extra clients log to client2.log, client3.log
#       and take the same -n/-x (no screenshots)
#   -y  extra arguments for the HOST (e.g. "--panic=1:sd@100" for a wingman self-destruct)
#   HEADLESS=1 in the environment: no windows, muted (helpers: always)
#
# Logs: outdir/host.log, outdir/client.log; "NET ..." lines are the network stats,
# "PROF ..." the frame profile. Never kills Godot by image name: other agents run Godot too.

G="${G:-$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SECS=60
AUTO=full
NETSIM=""
SHOTS="20,40"
OUT=""
EXTRA=""
PORT=7777
HEXTRA=""
CLIENTS=1
while getopts "t:a:n:s:o:x:p:y:c:" o; do
	case $o in
		t) SECS=$OPTARG ;;
		a) AUTO=$OPTARG ;;
		n) NETSIM=$OPTARG ;;
		s) SHOTS=$OPTARG ;;
		o) OUT=$OPTARG ;;
		x) EXTRA=$OPTARG ;;
		p) PORT=$OPTARG ;;
		y) HEXTRA=$OPTARG ;;
		c) CLIENTS=$OPTARG ;;
		*) sed -n 2,22p "$0"; exit 1 ;;
	esac
done
[ -x "$G" ] || { echo "Godot not found: $G"; exit 1; }
OUT="${OUT:-$ROOT/recordings/mp_$(date +%Y%m%d_%H%M%S)}"
mkdir -p "$OUT/shots"
SIM_ARG=()
[ -n "$NETSIM" ] && SIM_ARG=("--netsim=$NETSIM")
HL="--audio-driver Dummy"  # (always muted: the Developer's standing rule, windowed runs included)
[ -n "$HEADLESS" ] && HL="--headless --audio-driver Dummy"  # HEADLESS=1 tools/mp_test.sh ...: no windows, muted (no screenshots)

echo "mp_test: auto=$AUTO secs=$SECS netsim=${NETSIM:-none} -> $OUT"
"$G" $HL --path "$ROOT" --resolution 640x360 --position 20,40 -- \
	--host --port=$PORT --wait=$((CLIENTS + 1)) --timeout=30 --auto="$AUTO" --quit="$SECS" --prof --netstats \
	--shots="$OUT/shots_host" $HEXTRA < /dev/null > >(cat > "$OUT/host.log") 2>&1 &  # --shots with no --at: no pictures, but test mode + --quit work
HOST=$!
sleep 3
"$G" $HL --path "$ROOT" --resolution 640x360 --position 680,40 -- \
	--join=127.0.0.1 --port=$PORT --auto="$AUTO" --quit="$SECS" --prof --netstats "${SIM_ARG[@]}" \
	--shots="$OUT/shots" --at="$SHOTS" $EXTRA < /dev/null > >(cat > "$OUT/client.log") 2>&1 &
CLIENT=$!
MORE=""
for i in $(seq 2 "$CLIENTS"); do
	"$G" $HL --path "$ROOT" --resolution 640x360 --position $((680 + i * 40)),$((40 + i * 200)) -- 		--join=127.0.0.1 --port=$PORT --auto="$AUTO" --quit="$SECS" --prof --netstats "${SIM_ARG[@]}" 		--shots="$OUT/shots$i" $EXTRA < /dev/null > >(cat > "$OUT/client$i.log") 2>&1 &
	MORE="$MORE $!"
done

winpid() { cat "/proc/$1/winpid" 2>/dev/null || echo "$1"; }
stop() {  # only our own processes
	for p in $HOST $CLIENT $MORE; do
		if kill -0 "$p" 2>/dev/null; then
			taskkill //PID "$(winpid "$p")" //T //F > /dev/null 2>&1 || kill -9 "$p" 2>/dev/null
		fi
	done
}
trap stop INT TERM

# --quit counts mission time (from the sortie start, plus loading), so allow some slack.
DEADLINE=$((SECONDS + SECS + 45))
while [ $SECONDS -lt $DEADLINE ]; do
	kill -0 $HOST 2>/dev/null || kill -0 $CLIENT 2>/dev/null || break
	sleep 1
done
stop
wait 2>/dev/null
sleep 1  # (each log comes through a pipe and a cat: a debug Godot flushes stdout on every print, ~2 ms to a file, ~10 us to a pipe; let the cats finish)

echo "--- host"
grep -E "^(NET|NETSIM|TEST)|ERROR|SCRIPT ERROR" "$OUT/host.log" | tail -n 12
echo "--- client"
grep -E "^(NET|NETSIM|TEST|SMOOTH)|ERROR|SCRIPT ERROR" "$OUT/client.log" | tail -n 12
echo "logs: $OUT"
