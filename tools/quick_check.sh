#!/usr/bin/env bash
# The "does it still work" check (code review 2026-11-16): after a change, before a build.
#
#   tools/quick_check.sh          fast (~1 min): every script parses, the net RPC rule holds, no bad % formats, decals sit on their plates
#   tools/quick_check.sh full     fast + a short headless run of the menu and key debug scenes (~6 min)
#
# Headless, muted, one Godot at a time, test saves only. Script errors only: no playthroughs, no balance.
# Prints one PASS/FAIL line per check and "QUICK CHECK: PASS|FAIL" last; exit 1 on any failure.
# Logs: recordings/quick_check_<time>/.
cd "$(dirname "$0")/.."
source tools/godot_path.sh
mode="${1:-fast}"
OUT="recordings/quick_check_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$OUT"
FAILS=0
res() {  # res NAME OK(0/1) DETAIL
	if [ "$2" = 0 ]; then echo "PASS  $1  $3"; else echo "FAIL  $1  $3"; FAILS=$((FAILS + 1)); fi
}

# 1. Every script parses (a missing name, a wrong type, a layer-chain slip: tools/split_gd.py). XINBA'S MOD too: his classes extend
#    ours, so a changed signature in swarm.gd, fort_class.gd ... breaks his while ours still parses.
timeout 600 "$G" --headless --path . -s tools/parse_check.gd -- scripts/*.gd scripts/xinba/*.gd scripts/xinba/*/*.gd > "$OUT/parse.log" 2>&1
sum=$(grep -E '^PARSE SUMMARY' "$OUT/parse.log")
grep -q 'fail=0' <<< "$sum"; res "parse" $? "${sum#PARSE SUMMARY }$(grep '^PARSE FAIL' "$OUT/parse.log" | head -5 | sed 's/^PARSE FAIL res:\/\// | /' | tr -d '\n')"

# 2. The net rule: every any_peer RPC checks its sender (docs/architecture/NET_RULES.md).
python tools/rpc_lint.py > "$OUT/rpc.log" 2>&1
r=$?; res "rpc senders" $r "$(tail -1 "$OUT/rpc.log" | sed 's/^RPC LINT //')$( [ $r != 0 ] && grep -v 'PASS\|FAIL:' "$OUT/rpc.log" | head -3 | sed 's/^RPC LINT / | /' | tr -d '\n')"

# 2b. Formats: no "%d" / "%f" given text, a bool or null ("String formatting error: a number is required": tools/fmt_lint.py).
python tools/fmt_lint.py > "$OUT/fmt.log" 2>&1
r=$?; res "formats" $r "$(tail -1 "$OUT/fmt.log" | sed 's/^FMT LINT //')$( [ $r != 0 ] && grep '^FMT BAD' "$OUT/fmt.log" | head -3 | sed 's/^FMT BAD / | /' | tr -d '\n')"

# 3. Every TSF's livery decals are where its model's plates are now (tools/f4_decals.py: run again after a re-export).
for m in f4 f16 f15 t94; do
	[ $m = f4 -o $m = f16 ] && [ ! -f tools/blender/f4_game_export.py ] && { echo "SKIP  decals: $m  (no tools/blender on this branch: check it on master)"; continue; }
	out=$(python tools/f4_decals.py $m --check 2>&1); r=$?
	res "decals: $m" $r "$(tail -1 <<< "$out" | sed "s/^DECALS $m: //")"
done

if [ "$mode" = full ]; then
	# 4. Boots: the main menu, then one debug scene per mission and per core system, ~12 s each.
	out=$(timeout 180 "$G" --headless --audio-driver Dummy --path . --quit-after 600 2>&1)  # (the menu: 600 frames)
	n=$(grep -cE 'SCRIPT ERROR|Parse Error' <<< "$out"); printf '%s\n' "$out" > "$OUT/menu.log"
	[ "$n" = 0 ]; res "boot: menu" $? "errors=$n"
	for s in play_intro_sim play_hive_horde play_laserjagd play_seawall ff_first_fight eject_v2_wing feed_civilian gun_range_beta sword_dojo; do
		line=$(tools/smoke_scene.sh "$s" 12 2> /dev/null | tee "$OUT/$s.log" | tail -1)
		n=$(sed -nE 's/.*errors=([0-9]+).*/\1/p' <<< "$line")
		code=$(sed -nE 's/.*exit=([0-9]+).*/\1/p' <<< "$line")
		[ "${n:-1}" = 0 ] && [ "${code:-1}" = 0 ]; res "boot: $s" $? "exit=$code errors=$n"
	done
fi

if [ "$FAILS" = 0 ]; then echo "QUICK CHECK ($mode): PASS   logs: $OUT"; exit 0; fi
echo "QUICK CHECK ($mode): FAIL ($FAILS)   logs: $OUT"
exit 1
