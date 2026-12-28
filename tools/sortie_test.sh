#!/usr/bin/env bash
# Independent sorties, on one PC (port 7793): two copies through the lounge.
#
#   tools/sortie_test.sh [-m alone|together] [-o outdir]
#
#   alone     (default) the client primes, launches alone and flies a local sortie (--auto) while
#             the host idles in the lounge: the host must see the ticker, then the client back
#   together  the host primes (its WING: 01 left empty, a generated pilot in 02), both sit and
#             launch: host-run co-op, everyone back after 25 s; both fly the host's WING
#             (SORTIE TEST ... wing: PASS lines)
#   led       a GUEST leads: the client primes, both sit and press R as players do, the client's countdown
#             launches it with the host aboard (SORTIE TEST ... LED lines: each machine's phase and readies)
#   watch     like alone, and the host opens the MISSION WATCH terminal and follows the client's
#             sortie (screenshots; feed bytes/s and build cost in the logs: WATCH lines)
#             and the two talk: base -> cockpit datalink, cockpit -> terminal (COMMS / WATCH lines)
#   watchhost the same with the HOST flying alone (a host-run sortie) and the client watching
#   cancel    CANCEL SORTIE in MP: the host scrubs the client's sortie, the client is refused the
#             host's, the host scrubs one in the launch countdown and one mid-briefing
#   alonekia  like alone, and Kagari (slot 01) self-destructs in the client's own sortie: the client
#             reports it, the host records it (hall, roster, recruit) and syncs everyone (SORTIE TEST
#             ... zero lines, PILOTGEN REPORT / KIA / RECRUIT lines)
#   lock      the multiplayer STORY LOCK (port 7795): the client's board (STORY greyed, HOST ONLY),
#             its story prime refused, a forged one ignored, its sortie primed (allowed) and
#             cancelled; the host primes Story Mission 2 and flies it alone, the client stays
#             (LOCK TEST PASS/FAIL lines)
#   kiri      the host primes PROLOGUE I and sits: its briefing seat shows Kirishima on both
#             machines (not the host's own pilot), the briefing proceeds; the client watches
#             (port 7796; KIRI TEST PASS/FAIL lines)
#   back      the client primes while the host's lobby is out (its board wiped without a word), the host
#             walks back in: it must be told of the client's sortie (port 7795)
#
# Screenshots + logs in outdir (default recordings/sortie_<time>). Never kills Godot by image
# name: only the two copies it started, by their own PIDs.

G="${G:-$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE=alone
OUT=""
while getopts "m:o:" o; do
	case $o in
		m) MODE=$OPTARG ;;
		o) OUT=$OPTARG ;;
		*) sed -n 2,26p "$0"; exit 1 ;;
	esac
done
case $MODE in
	alone|together|led|watch|watchhost|cancel|alonekia|lock|kiri|back) ;;  # (all on the iso base: scripts/iso_net_tests.gd)
	*) echo "SORTIE TEST $MODE: no such mode"; sed -n 2,26p "$0"; exit 1 ;;
esac
case $MODE in  # (each mode's own length, unless MAXT says otherwise)
	watch|watchhost) MAXT="${MAXT:-200}" ;;
	lock) MAXT="${MAXT:-135}" ;;
	kiri) MAXT="${MAXT:-70}" ;;
	back) MAXT="${MAXT:-70}" ;;
esac
OUT="${OUT:-$ROOT/recordings/sortie_$(date +%Y%m%d_%H%M%S)}"
mkdir -p "$OUT"
SUF=""
[ "$MODE" = together ] && SUF=2
[ "$MODE" = led ] && SUF=3
[ "$MODE" = watch ] && SUF=w
[ "$MODE" = watchhost ] && SUF=v
[ "$MODE" = cancel ] && SUF=c
[ "$MODE" = kiri ] && SUF=kiri
[ "$MODE" = back ] && SUF=back
CEXTRA=""
[ "$MODE" = alonekia ] && CEXTRA="--panic=1:sd@8"
EXTRA=""
[ "$MODE" = watch ] || [ "$MODE" = watchhost ] && EXTRA="--watchstats --netstats"
FLAG="res://scenes/chibi_lobby.tscn -- --iso-test-sortie"  # (the iso base: scripts/iso_net_tests.gd; the scene goes before the --)
HL="--audio-driver Dummy"  # (always muted: the Developer's standing rule, windowed runs included)
[ -n "$HEADLESS" ] && HL="--headless --audio-driver Dummy"  # HEADLESS=1 tools/sortie_test.sh ...: no windows (no screenshots)
[ "$MODE" = lock ] && SUF=lock
[ -n "$PORT" ] && EXTRA="$EXTRA --port=$PORT"  # PORT=n tools/sortie_test.sh ...: its own port (two runs at once never cross)
[ -n "$SORTIE_EXTRA" ] && EXTRA="$EXTRA $SORTIE_EXTRA"  # SORTIE_EXTRA="--recorder-test ..." tools/sortie_test.sh ...: more arguments for both
HEXTRA="$HOST_EXTRA"  # HOST_EXTRA / CLIENT_EXTRA="--kia=me@30 ...": arguments for one copy only (e.g. who dies when)
CEXTRA="$CEXTRA $CLIENT_EXTRA"

HHL="$HL"; HRES=960x540; [ -n "$HOST_WINDOW" ] && HHL="--audio-driver Dummy" && HRES=$HOST_WINDOW  # HEADLESS=1 HOST_WINDOW=1600x900 ...: the host's copy alone in a window (a screenshot)
"$G" $HHL --path "$ROOT" --resolution $HRES --position 1900,600 $FLAG=host$SUF:"$OUT" --auto=cruise $EXTRA $HEXTRA < /dev/null > >(cat > "$OUT/host.log") 2>&1 &
HOST=$!
sleep 2
"$G" $HL --path "$ROOT" --resolution 960x540 --position 1900,600 $FLAG=client$SUF:"$OUT" --auto=cruise $EXTRA $CEXTRA < /dev/null > >(cat > "$OUT/client.log") 2>&1 &
CLIENT=$!

winpid() { cat "/proc/$1/winpid" 2>/dev/null || echo "$1"; }
stop() {
	for p in $HOST $CLIENT; do
		kill -0 "$p" 2>/dev/null && { taskkill //PID "$(winpid "$p")" //T //F > /dev/null 2>&1 || kill -9 "$p" 2>/dev/null; }
	done
}
trap stop INT TERM
DEADLINE=$((SECONDS + ${MAXT:-150}))  # MAXT=n: a longer run (a sortie flown further than 25 s)
while [ $SECONDS -lt $DEADLINE ]; do
	kill -0 $HOST 2>/dev/null || kill -0 $CLIENT 2>/dev/null || break
	sleep 1
done
stop
wait 2>/dev/null
sleep 1  # (each log comes through a pipe and a cat: a debug Godot flushes stdout on every print, ~2 ms to a file, ~10 us to a pipe; let the cats finish)
echo "--- host"
grep -E "^(SORTIE|NET|NETPANEL|SPECTATE|TEST|shot|WATCH|CANCEL|LOCK|KIRI|BRIEFING SEAT|STORY|PILOTGEN (REPORT|KIA|RECRUIT|AWAY|WING)|ZERO|BUGNOTE TEST)|SCRIPT ERROR|ERROR:" "$OUT/host.log" | grep -v "RID allocations" | tail -n 40
echo "--- client"
grep -E "^(SORTIE|NET|NETPANEL|SPECTATE|TEST|shot|LAUNCH|WATCH|CANCEL|LOCK|KIRI|BRIEFING SEAT|STORY|PILOTGEN (REPORT|KIA|RECRUIT|AWAY|WING)|ZERO|PANIC|BUGNOTE TEST)|SCRIPT ERROR|ERROR:" "$OUT/client.log" | grep -v "RID allocations" | tail -n 40
echo "logs: $OUT"
if grep -q "SORTIE TEST host: PASS" "$OUT/host.log" && grep -q "SORTIE TEST client: PASS" "$OUT/client.log" && ! grep -q "SCRIPT ERROR" "$OUT/host.log" "$OUT/client.log"; then
	echo "SORTIE TEST $MODE: PASS"
	exit 0
fi
echo "SORTIE TEST $MODE: FAIL"
exit 1
