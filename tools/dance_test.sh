#!/usr/bin/env bash
# G in the base: DANCE (scripts/lobby_dance.gd), scripts/iso_net_tests.gd "dance":
#
#   tools/dance_test.sh [-o outdir] [-s]     (PORT=n for another port than 7796)
#
# Online, headless: the client presses G, the host sees the same dance on its clock, then the next one, then sees it
# end when the client walks off. -s: the solo run instead, windowed and small (every dance photographed into outdir).
# Test saves and settings only. Never kills Godot by image name: only its own PIDs.

G="${G:-$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT=""
SOLO=0
while getopts "o:s" o; do
	case $o in
		o) OUT=$OPTARG ;;
		s) SOLO=1 ;;
		*) sed -n 2,8p "$0"; exit 1 ;;
	esac
done
OUT="${OUT:-$ROOT/recordings/dance_$(date +%Y%m%d_%H%M%S)}"
mkdir -p "$OUT"
if [ "$SOLO" = 1 ]; then
	timeout 120 "$G" --path "$ROOT" --resolution 960x540 --position 1900,600 --audio-driver Dummy res://scenes/chibi_lobby.tscn -- --iso-test-dance=solo:"$OUT" < /dev/null > "$OUT/solo.log" 2>&1
	grep -E "SCRIPT ERROR|DANCE TEST" "$OUT/solo.log"
	grep -q "DANCE TEST solo: PASS" "$OUT/solo.log" && ! grep -q "SCRIPT ERROR" "$OUT/solo.log" && echo "DANCE SOLO: PASS" && exit 0
	echo "DANCE SOLO: FAIL ($OUT)"; exit 1
fi
HL="--headless --audio-driver Dummy"
PORTARG="--port=${PORT:-7796}"
timeout 120 "$G" $HL --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-dance=host:"$OUT" $PORTARG < /dev/null > "$OUT/host.log" 2>&1 &
HOST=$!
sleep 2
timeout 120 "$G" $HL --path "$ROOT" res://scenes/chibi_lobby.tscn -- --iso-test-dance=client:"$OUT" $PORTARG < /dev/null > "$OUT/client.log" 2>&1 &
CLIENT=$!
wait $HOST $CLIENT 2>/dev/null
echo "--- host"
grep -E "SCRIPT ERROR|DANCE TEST" "$OUT/host.log"
echo "--- client"
grep -E "SCRIPT ERROR|DANCE TEST" "$OUT/client.log"
FAIL=0
grep -q "DANCE TEST host: PASS" "$OUT/host.log" || FAIL=1
grep -q "DANCE TEST client: PASS" "$OUT/client.log" || FAIL=1
grep -q "SCRIPT ERROR" "$OUT/host.log" "$OUT/client.log" && FAIL=1
[ "$FAIL" = 0 ] && echo "DANCE TEST: PASS" || echo "DANCE TEST: FAIL ($OUT)"
exit $FAIL
