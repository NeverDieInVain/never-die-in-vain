#!/usr/bin/env bash
# SCALE TO PLAYERS and MINIMUM PLAYERS (scripts/custom_missions/player_scale.gd), headless and muted. Saves go to OUT/appdata: APPDATA
# points there, and the ones with a script of their own (run.gd) refuse to run anywhere else.
#   tools/player_scale/test.sh [-o outdir] [unit page shots fly win two late]   (none named: unit; shots opens a window). unit first: it makes the missions
cd "$(dirname "$0")/../.."
source tools/godot_path.sh
OUT="recordings/player_scale"
[ "$1" = -o ] && { OUT="$2"; shift 2; }
mkdir -p "$OUT/appdata"
OUT="$(cd "$OUT" && pwd -W)"
case "$OUT" in ?:/*) ;; *) echo "no output folder"; exit 2;; esac
export APPDATA="$(cygpath -w "$OUT/appdata")" LOCALAPPDATA="$(cygpath -w "$OUT/appdata")"
FAIL=0
PORT=${PORT:-7965}
fly() { timeout $(($2 + 150)) "$G" --headless --audio-driver Dummy --path . -- "--op-file=$OUT/op.json" --auto=story --invuln --quit=$2 --port=$PORT "${@:3}" < /dev/null > "$OUT/$1.log" 2>&1; }  # fly LOG SECS ARGS...
has() { grep -qE "$2" "$OUT/$1.log" && echo "ok    $1: $3" || { FAIL=1; echo "FAIL  $1: $3"; }; }
hasnt() { grep -qE "$2" "$OUT/$1.log" && { FAIL=1; echo "FAIL  $1: $3"; } || echo "ok    $1: $3"; }
run() { timeout 280 "$G" --audio-driver Dummy --path . "${@:2}" -s tools/player_scale/run.gd -- --pilot-slots --ps-run=$1 --ps-dir="$OUT" $EXTRA < /dev/null > "$OUT/${NAME:-$1}.log" 2>&1
	grep -E "^PSCALE|SCRIPT ERROR|Parse Error|^    " "$OUT/${NAME:-$1}.log" | cut -c1-260 | grep -v "TEST ok" | head -${LINES_MAX:-90}
	grep -qE "^PSCALE ${1^^}: PASS" "$OUT/${NAME:-$1}.log" && ! grep -qE "SCRIPT ERROR|Parse Error" "$OUT/${NAME:-$1}.log" || { FAIL=1; echo "FAIL  ${NAME:-$1}"; }; }
for n in ${*:-unit}; do
	echo "--- $n"
	case $n in
		unit|page) run $n --headless;;
		shots) NAME=shots EXTRA=--ps-shots run page --resolution ${RES:-1280x720};;  # (a window: one Godot at a time)
		fly) for p in 1 4; do fly solo$p 45 --op-players=$p; has solo$p "PLAYERS $p launched" "flown as $p"; hasnt solo$p "SCRIPT ERROR" "no script errors"; done
			has solo1 "PSNUM .*\"forts\":1,.*\"players\":1" "alone: the second Fort-class isn't there"; has solo4 "PSNUM .*\"forts\":2,.*\"players\":4" "as 4: it is";;
		win) timeout 280 "$G" --headless --fixed-fps 60 --render-thread safe --audio-driver Dummy --path . res://main.tscn -- --pilot-slots "--op-file=$OUT/absent.json" --op-watch "--op-test=$OUT/win.json" --op-minutes=4 --op-players=1 --no-mods < /dev/null > "$OUT/win.log" 2>&1
			has win "PLAYERS 1 launched" "flown as 1"; hasnt win "SCRIPT ERROR" "no script errors"
			grep -qE '"ended": *"won"' "$OUT/win.json" && echo "ok    won with the units away" || { FAIL=1; echo "FAIL  not won"; };;
		two) fly host 50 --host --wait=2 --timeout=120 & sleep 3; fly guest 50 --join=127.0.0.1; wait
			for w in host guest; do has $w "PLAYERS 2 launched" "2 counted"; hasnt $w "SCRIPT ERROR" "no script errors"; done
			a="$(grep -o "PSNUM .*" "$OUT/host.log" | tail -1)"; b="$(grep -o "PSNUM .*" "$OUT/guest.log" | tail -1)"; echo "$a"
			[ -n "$a" ] && [ "$a" = "$b" ] && echo "ok    both have the same numbers" || { FAIL=1; echo "FAIL  the numbers differ: $b"; };;
		late) python tools/join_test.py --op "$OUT/op.json" --at 15 --for 40 --port $PORT --auto story --host="--wing-size=8" --out "$OUT/late" > "$OUT/late.log" 2>&1; tail -4 "$OUT/late.log"
			a="$(grep -ho "PSNUM .*" "$OUT/late/host.log" | tail -1)"; b="$(grep -ho "PSNUM .*" "$OUT/late/guest1.log" | tail -1)"; echo "$a"
			[ -n "$a" ] && [ "$a" = "$b" ] && echo "ok    the late one has the host's numbers" || { FAIL=1; echo "FAIL  the numbers differ: $b"; }
			grep -q "SCRIPT ERROR" "$OUT/late/host.log" "$OUT/late/guest1.log" && { FAIL=1; echo "FAIL  script errors"; };;
	esac
done
[ $FAIL = 0 ] && echo "PLAYER SCALE TEST: PASS" || echo "PLAYER SCALE TEST: FAIL"
exit $FAIL
