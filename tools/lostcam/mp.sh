#!/usr/bin/env bash
# A lost pilot's free camera (FreeCam.lost), a host and one guest, headless on test saves.
#   bash tools/lostcam/mp.sh OUT OP PORT SECS "HOST ARGS" "GUEST ARGS"      (OP: a .json here)
# A machine that isn't watching needs --auto=story in its arguments.
cd "$(dirname "$0")/../.."; . tools/godot_path.sh
OUT=$1; OP=$2; PORT=$3; SECS=$4
FILE=tools/lostcam/$OP.json; [ -f "$FILE" ] || FILE=$OP  # (or any mission file)
mkdir -p "$OUT"
run() { timeout $((SECS + 150)) "$G" --headless --audio-driver Dummy --path . -- --op-file=$FILE --quit=$SECS --shots="$OUT" --port=$PORT "$@" < /dev/null; }
run --host --wait=2 --timeout=120 $5 > "$OUT/host.log" 2>&1 &
sleep 3
run --join=127.0.0.1 $6 > "$OUT/guest.log" 2>&1 &
wait
for w in host guest; do echo "== $OP $w | script errors $(grep -c 'SCRIPT ERROR' "$OUT/$w.log")"; grep -hE 'LOSTCAM|FREE CAMERA FOR|SPECTATE (start|stop|TEST)|RESPAWN .*(back)|TAKEOVER .*(took|test)|TEST (kia|debrief)|WATCHER|FREE CAMERA here|REWARDS|EVENTS .*ending' "$OUT/$w.log" | cut -c1-230; done
