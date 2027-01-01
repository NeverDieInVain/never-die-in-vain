#!/usr/bin/env bash
# NO TUTORIAL IN A TSA (GitHub issue 20): tools/tutorial_tsa_test.gd, headless and muted, every case at once (~1 min). Each copy's
# saves go to OUT/appdata_<case>: APPDATA points there, and the test refuses to run anywhere else. Only its own processes are stopped.
#   tools/tutorial_tsa.sh [case ...]      (no case: all) ; PORT=7951   Prints a line per case, then TUTORIAL TSA: PASS | FAIL
cd "$(dirname "$0")/.."
source tools/godot_path.sh
mkdir -p recordings/tutorial_tsa
OUT="$(cd recordings/tutorial_tsa && pwd -W)"
PORT=${PORT:-7951}
WANT=" ${*:-basic moves survival cqb custom f15 mission coop} "
RUN=()
go() { # CASE ARGS...
	local c=$1; shift
	RUN+=("$c")
	rm -rf "$OUT/appdata_$c"; mkdir -p "$OUT/appdata_$c"
	APPDATA="$(cygpath -w "$OUT/appdata_$c")" LOCALAPPDATA="$(cygpath -w "$OUT/appdata_$c")" timeout "${SECS:-240}" "$G" --headless --audio-driver Dummy --path . res://tools/tutorial_tsa_test.tscn -- \
		--port=$PORT "$@" < /dev/null > "$OUT/$c.log" 2>&1 &
}
on() { [[ "$WANT" == *" $1 "* ]]; }
on basic && go basic --tt-mission=training
on moves && go moves --tt-mission=training_moves --step=mv_pivot
on survival && go survival --tt-mission=training_survival
on cqb && go cqb --tt-mission=training_cqb
on custom && go custom --tt-mission=training_moves --step=mv_pivot --tt-pick=custom_a10
on f15 && go f15 --tt-mission=training_moves --step=mv_pivot --tt-pick=f15
on mission && go mission --tt-mission=line_cull   # (not a tutorial: the A-10 is flown)
if on coop; then
	go host --tt-role=host --tt-mission=training_moves --step=mv_pivot --mission=training_moves --tt-pick=a10k --tt-other=custom_a10 --host --wait=9 --timeout=999
	sleep 4
	go guest --tt-role=guest --tt-mission=training_moves --step=mv_pivot --tt-pick=custom_a10 --tt-other=a10k --join=127.0.0.1
fi
wait
BAD=0
for c in "${RUN[@]}"; do
	n=$(grep -cE 'SCRIPT ERROR|Parse Error' "$OUT/$c.log")
	r=$(grep -E '^TUTTSA (PASS|FAIL \()' "$OUT/$c.log" | tail -1)
	[ "$r" = "TUTTSA PASS" ] && [ "$n" = 0 ] || BAD=$((BAD + 1))
	echo "$c: ${r:-no result}, script errors=$n"
	grep -E '^TUTTSA FAIL  |SCRIPT ERROR|Parse Error' "$OUT/$c.log" | head -6 | cut -c1-300
done
[ "$BAD" = 0 ] && { echo "TUTORIAL TSA: PASS   logs: $OUT"; exit 0; }
echo "TUTORIAL TSA: FAIL ($BAD)   logs: $OUT"
exit 1
