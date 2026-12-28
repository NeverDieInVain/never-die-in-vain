#!/usr/bin/env bash
# SEVERAL OBJECTIVES (scripts/custom_missions/objectives.gd, scripts/story_objectives.gd), headless and muted. Saves go to OUT/appdata: APPDATA
# points there, and the ones with a script of their own (run.gd) refuse to run anywhere else.
#   tools/objectives/test.sh [-o outdir] [unit page shots hud win lose fort fort2 heavy heavy2 two late]   (none named: unit; shots and hud open a window). unit first: it makes the missions
cd "$(dirname "$0")/../.."
source tools/godot_path.sh
OUT="recordings/objectives"
[ "$1" = -o ] && { OUT="$2"; shift 2; }
mkdir -p "$OUT/appdata"
OUT="$(cd "$OUT" && pwd -W)"
case "$OUT" in ?:/*) ;; *) echo "no output folder"; exit 2;; esac
export APPDATA="$(cygpath -w "$OUT/appdata")" LOCALAPPDATA="$(cygpath -w "$OUT/appdata")"
FAIL=0
PORT=${PORT:-7985}
has() { grep -qE "$2" "$OUT/$1.log" && echo "ok    $1: $3" || { FAIL=1; echo "FAIL  $1: $3"; }; }
hasnt() { grep -qE "$2" "$OUT/$1.log" && { FAIL=1; echo "FAIL  $1: $3"; } || echo "ok    $1: $3"; }
fly() { timeout $(($2 + 150)) "$G" --headless --audio-driver Dummy --path . -- "--op-file=$OUT/$3.json" --auto=story --invuln --radiolog --quit=$2 --port=$PORT "${@:4}" < /dev/null > "$OUT/$1.log" 2>&1; }  # fly LOG SECS OP ARGS...
run() { timeout 280 "$G" --audio-driver Dummy --path . "${@:2}" -s tools/objectives/run.gd -- --pilot-slots --ob-run=$1 --ob-dir="$OUT" $EXTRA < /dev/null > "$OUT/${NAME:-$1}.log" 2>&1
	grep -E "^OBJECTIVES|SCRIPT ERROR|Parse Error|^    |refuses" "$OUT/${NAME:-$1}.log" | cut -c1-330 | grep -v "TEST ok" | head -${LINES_MAX:-60}
	grep -qE "^OBJECTIVES ${1^^}: PASS" "$OUT/${NAME:-$1}.log" && ! grep -qE "SCRIPT ERROR|Parse Error" "$OUT/${NAME:-$1}.log" || { FAIL=1; echo "FAIL  ${NAME:-$1}"; }; }
# the last state of the objectives a log tells
state() { grep -hoE "OBJECTIVES? [0-9.]+ .*" "$1" | tail -4; }
ends() { timeout 280 "$G" --headless --fixed-fps 60 --render-thread safe --audio-driver Dummy --path . res://main.tscn -- --pilot-slots "--op-file=$OUT/op_$1.json" --op-watch "--op-test=$OUT/$1.json" --op-minutes=${MINUTES:-8} --radiolog --no-mods $ARGS < /dev/null > "$OUT/$1.log" 2>&1
	hasnt $1 "SCRIPT ERROR" "no script errors"
	grep -qE "\"ended\": *\"$2\"" "$OUT/$1.json" && echo "ok    $1: $2" || { FAIL=1; echo "FAIL  $1: not $2"; }
	python -c "import json,sys; r=json.load(open(sys.argv[1],encoding='utf8')); print(r['ended'], r['ran_s'], json.dumps(r['objectives']))" "$OUT/$1.json"; }
for n in ${*:-unit}; do
	echo "--- $n"
	case $n in
		unit|page) run $n --headless;;
		shots) NAME=shots EXTRA=--ob-shots run page --resolution ${RES:-1280x720};;  # (a window: one Godot at a time)
		hud) NAME=hud_${KIND:-plain} EXTRA="--auto=story --invuln --ob-kind=${KIND:-plain}" run hud --resolution ${RES:-1280x720};;  # (a window; KIND=plain | lore | big)
		win) ends win won;;
		lose) ends lose lost;;
		fort) ARGS="--fort-kill=${KILL:-40}" ends fort won;;  # (two Fort-class killed, a third that comes for it: KILL=0 leaves them to the test pilot)
		fort2) fly fhost 100 op_fort --host --wait=2 --timeout=120 --fort-kill=45 & sleep 3; fly fguest 100 op_fort --join=127.0.0.1; wait
			for w in fhost fguest; do hasnt $w "SCRIPT ERROR" "no script errors"; done
			for x in "pair done" "last active" "last done"; do has fguest "from the host: .*$x" "$x"; done
			has fhost "OBJECTIVES .*all done: won" "won"; state "$OUT/fguest.log";;
		heavy) MINUTES=6 ends heavy won;;  # (the test pilot's own guns: one, then one an event brings up)
		heavy2) fly hhost 75 op_heavy --host --wait=2 --timeout=120 --opst-kill=30 & sleep 3; fly hguest 75 op_heavy --join=127.0.0.1; wait
			for w in hhost hguest; do hasnt $w "SCRIPT ERROR" "no script errors"; done
			for x in "first done" "last active" "last done"; do has hguest "from the host: .*$x" "$x"; done
			has hhost "OBJECTIVES .*all done: won" "won"; state "$OUT/hguest.log";;
		two) fly host 55 op_many --host --wait=2 --timeout=120 & sleep 3; fly guest 55 op_many --join=127.0.0.1; wait
			for w in host guest; do hasnt $w "SCRIPT ERROR" "no script errors"; done
			for x in "farp done" "ridge failed" "bridge active" "spare active"; do has guest "from the host: .*$x" "$x"; done;;
		late) python tools/join_test.py --op "$OUT/op_many.json" --at 20 --for 40 --port $PORT --auto story --host="--wing-size=8 --radiolog" --guest=--radiolog --out "$OUT/late" > "$OUT/late.log" 2>&1; tail -4 "$OUT/late.log"
			cp "$OUT/late/guest1.log" "$OUT/latecomer.log"; hasnt latecomer "SCRIPT ERROR" "no script errors"
			has latecomer "OBJECTIVES .*(taken|from the host): .*farp done.*convoy active" "one done and one active, as the host has them"; state "$OUT/latecomer.log";;
	esac
done
[ $FAIL = 0 ] && echo "OBJECTIVES TEST: PASS" || echo "OBJECTIVES TEST: FAIL"
exit $FAIL
