#!/usr/bin/env bash
# A co-op respawn, checked on both machines (tools/respawn_dark/check.gd): a host and one guest, headless.
#   bash tools/respawn_dark/mp.sh OUT HOST_KIND GUEST_KIND [op|op_lose] [port] [extra args for both]
cd "$(dirname "$0")/../.."; . tools/godot_path.sh
OUT=$1; HK=$2; GK=$3; OP=${4:-op}; PORT=${5:-7791}; shift 5
mkdir -p "$OUT"
run() { timeout 150 "$G" --headless --audio-driver Dummy --path . -s tools/respawn_dark/check.gd -- --op-file=tools/respawn_dark/$OP.json --quit=110 --port=$PORT "$@" < /dev/null; }
run --host --wait=2 --timeout=40 --rd-kind=$HK --rd-watch=45 "${@:1}" > "$OUT/host.log" 2>&1 &
sleep 3
run --join=127.0.0.1 --rd-kind=$GK --rd-watch=15 --netsim=150,30,2 "${@:1}" > "$OUT/guest.log" 2>&1 &
wait
for w in host guest; do echo "== $w ($HK / $GK, $OP): $(grep -E '^RD (PASS|FAIL)' "$OUT/$w.log" || echo NO RESULT) | errs $(grep -c 'SCRIPT ERROR' "$OUT/$w.log")"; done
