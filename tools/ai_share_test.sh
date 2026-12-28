#!/usr/bin/env bash
# AI chat sharing over the net (scripts/ai_share_test.gd AiShareTest), in the iso base (scripts/iso_net_tests.gd):
#
#   tools/ai_share_test.sh [-o outdir] [-r]     (PORT=n for another port than 7795)
#
# Two processes: the host shares AI chat (a mock relay: no HTTP, no key); the client has no key
# and talks through the host's relay: the reply, the memory summary, a malformed request, the rate
# limit, the cap, sharing OFF (canned lines), then its own (fake) key taking priority.
# -r: ONE real call instead: the host relays with the OPENROUTER_API_KEY environment variable.
# Afterwards: the host's log must hold none of the client's words (the ZEBRAMARK marker) and no
# log any "sk-or-" key text. Always headless and muted, test saves and settings only. Never kills
# Godot by image name: only its own PIDs.

G="${G:-$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT=""
REAL=0
while getopts "o:r" o; do
	case $o in
		o) OUT=$OPTARG ;;
		r) REAL=1 ;;
		*) sed -n 2,13p "$0"; exit 1 ;;
	esac
done
OUT="${OUT:-$ROOT/recordings/ai_share_$(date +%Y%m%d_%H%M%S)}"
mkdir -p "$OUT"
HL="--headless --audio-driver Dummy"
PORTARG="--port=${PORT:-7795}"
if [ "$REAL" = 1 ]; then
	HOSTARGS="--aishare-real"
	CLIENTARGS="--aishare-real --chat-nokey"
else
	HOSTARGS="--chat-relay-mock --chat-nokey"
	CLIENTARGS="--chat-relay-mock --chat-nokey"
fi

timeout 120 "$G" $HL --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-aishare=host:"$OUT" $PORTARG $HOSTARGS < /dev/null > "$OUT/host.log" 2>&1 &
HOST=$!
sleep 2
timeout 120 "$G" $HL --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-aishare=client:"$OUT" $PORTARG $CLIENTARGS < /dev/null > "$OUT/client.log" 2>&1 &
CLIENT=$!
wait $HOST $CLIENT 2>/dev/null
echo "--- host"
grep -E "SCRIPT ERROR|AISHARE|AI share|CharChat relay" "$OUT/host.log"
echo "--- client"
grep -E "SCRIPT ERROR|AISHARE|AI share|CharChat relay|CHAT host relay" "$OUT/client.log"
FAIL=0
grep -q "AISHARE client: PASS" "$OUT/client.log" || FAIL=1
[ "$REAL" = 1 ] || grep -q "AISHARE host: PASS" "$OUT/host.log" || FAIL=1
grep -q "SCRIPT ERROR" "$OUT/host.log" "$OUT/client.log" && FAIL=1
if grep -q "ZEBRAMARK" "$OUT/host.log"; then
	echo "PRIVACY: the host's log holds the guest's words"
	FAIL=1
fi
if grep -q "sk-or-" "$OUT/host.log" "$OUT/client.log"; then
	echo "LEAK: key text in a log"
	FAIL=1
fi
if [ "$FAIL" = 0 ]; then
	echo "AI SHARE TEST: PASS"
	exit 0
fi
echo "AI SHARE TEST: FAIL"
exit 1
