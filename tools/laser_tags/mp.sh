#!/usr/bin/env bash
# The red box on a Laser-class, host against guest (check.gd here): one host and one guest on this PC, headless, a settings file each.
#   bash tools/laser_tags/mp.sh OUT MISSION [beat|-] [port] [seconds] [extra args for both]
#   A MISSION BUILDER operation: MISSION and beat "-", then --op-file=tools/laser_tags/wake.json (a group asleep at its point till an event wakes it)
cd "$(dirname "$0")/../.."; . tools/godot_path.sh
OUT=$1; MIS=$2; BEAT=${3:--}; PORT=${4:-7841}; SECS=${5:-150}; shift 5
mkdir -p "$OUT"
O="$(cygpath -m "$OUT")"
B=(); [ "$MIS" != "-" ] && B=(--mission=$MIS --seed=7102); [ "$BEAT" != "-" ] && B+=(--beat=$BEAT)
run() { timeout $((SECS + 110)) "$G" --headless --audio-driver Dummy --path . -s tools/laser_tags/check.gd -- --quit=$SECS "${B[@]}" --auto=story --port=$PORT --settings-file="$O/$W.cfg" "$@" < /dev/null; }
W=host; run --host --wait=2 --timeout=60 "$@" > "$OUT/host.log" 2>&1 & H=$!
sleep 3
W=guest; run --join=127.0.0.1 --netsim=100,20,1 "$@" > "$OUT/guest.log" 2>&1 & C=$!
wait $H
sleep 2; taskkill //PID "$(cat /proc/$C/winpid 2>/dev/null || echo $C)" //T //F > /dev/null 2>&1
grep -hE "^LT box" "$OUT/guest.log"
python tools/laser_tags/compare.py "$O/host.log" "$O/guest.log"
echo "script errors: host $(grep -c 'SCRIPT ERROR' "$OUT/host.log"), guest $(grep -c 'SCRIPT ERROR' "$OUT/guest.log")"
