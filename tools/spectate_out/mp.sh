#!/usr/bin/env bash
# A lost host watching a friend (check.gd here): a host and one guest on this PC, headless, a settings file each, test saves only.
#   bash tools/spectate_out/mp.sh OUT [foot|pod|seat] [dead|alive] [port] [extra args for both]
cd "$(dirname "$0")/../.."; . tools/godot_path.sh
OUT=$1; KIND=${2:-foot}; WING=${3:-dead}; PORT=${4:-7831}; shift 4
mkdir -p "$OUT"
O="$(cygpath -m "$OUT")"
run() { timeout 260 "$G" --headless --audio-driver Dummy --path . -s tools/spectate_out/check.gd -- --mission=line_cull --seed=7102 --quit=200 --port=$PORT --settings-file="$O/$W.cfg" "$@" < /dev/null; }
W=host; run --host --wait=2 --timeout=60 --so-kind=$KIND --so-wing=$WING "$@" > "$OUT/host.log" 2>&1 & H=$!
sleep 3
W=guest; run --join=127.0.0.1 --netsim=100,20,1 "$@" > "$OUT/guest.log" 2>&1 & C=$!
wait $H
sleep 2; taskkill //PID "$(cat /proc/$C/winpid 2>/dev/null || echo $C)" //T //F > /dev/null 2>&1
grep -E "^SO " "$OUT/host.log"; echo "script errors: host $(grep -c 'SCRIPT ERROR' "$OUT/host.log"), guest $(grep -c 'SCRIPT ERROR' "$OUT/guest.log")"
