#!/bin/bash
# XINBA'S MOD, BUILT IN: his machines in real sorties, headless, on test saves only.
#   tools/xinba_machines.sh fleet [id,id]       every machine flown for some seconds (tools/xinba_machines_fleet.gd)
#   tools/xinba_machines.sh abilities [t,t]     each machine's own ability set off and measured (tools/xinba_machines_abilities.gd)
# Logs: recordings/xinba_machines/<which>.log (LOG=name for another)
cd "$(dirname "$0")/.." || exit 1
source tools/godot_path.sh
which="${1:-abilities}"
mkdir -p recordings/xinba_machines
log="recordings/xinba_machines/${LOG:-$which}.log"
args=(--xinba=on)
[ "$which" = fleet ] && args+=(--debug-scene=gun_range_beta) || args+=(--debug-scenes-file=res://tools/xinba_machines_scenes.json)
[ -n "$2" ] && args+=("--xb-only=$2")
timeout "${LIMIT:-2400}" "$G" --headless --fixed-fps 60 --audio-driver Dummy --path . "res://tools/xinba_machines_$which.tscn" -- "${args[@]}" > "$log" 2>&1
code=$?
grep -aE "XBFLEET (PASS|FAIL)|XBABIL|SCRIPT ERROR|Parse Error" "$log"
echo "exit $code"
exit $code
