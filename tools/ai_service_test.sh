#!/usr/bin/env bash
# The AI chat on a service other than OpenRouter (scripts/ai_service.gd: Ollama, any OpenAI-style one), against a
# stand-in server on this PC (tools/ai_service_mock.py): nothing goes online, no real key. scripts/ai_service_test.gd.
#
#   tools/ai_service_test.sh [-w]     (PORT=n for another port than 18434)
#
# -w: with a window, and pictures of the settings panel in the output folder. Otherwise headless, muted. Test settings only.
cd "$(dirname "$0")/.."
source tools/godot_path.sh
PORT="${PORT:-18434}"
OUT="$(pwd -W 2> /dev/null || pwd)/recordings/ai_service_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$OUT"
HL="--headless"
[ "$1" = "-w" ] && HL="--resolution 1280x720 --position 1900,600"
python tools/ai_service_mock.py "$PORT" > "$OUT/mock.log" 2>&1 &
MOCK=$!
trap 'kill $MOCK 2> /dev/null' EXIT
OPENROUTER_API_KEY= timeout 180 "$G" $HL --audio-driver Dummy --path . -- --menu-test="$OUT:aiservice=$PORT" --settings-file="aiservice_$$" --chat-nokey < /dev/null > "$OUT/game.log" 2>&1
grep -E "SCRIPT ERROR|Parse Error|AISERVICE" -A3 "$OUT/game.log" | grep -E "ERROR|Error|AISERVICE|at:"
if grep -q "test-key-123" <(grep -v "^AISERVICE" "$OUT/game.log"); then echo "LEAK: the key is in the log"; exit 1; fi
grep -q "AISERVICE: PASS" "$OUT/game.log" && ! grep -q "SCRIPT ERROR" "$OUT/game.log" && echo "AI SERVICE TEST: PASS  ($OUT)" && exit 0
echo "AI SERVICE TEST: FAIL  ($OUT)"
exit 1
