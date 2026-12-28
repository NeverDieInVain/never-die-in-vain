#!/usr/bin/env bash
# PILOT COMMS checked in THE FIRST SORTIE's patrol, headless: tools/face_link/check_comms.gd.
cd "$(dirname "$0")/../.."
source tools/godot_path.sh
mkdir -p recordings/comms
timeout 500 "$G" --headless --audio-driver Dummy --path . res://tools/face_link/check_comms.tscn -- --auto=formation --mission=story_01 --beat=patrol2 --invuln --settings-file=comms_check --comms-check=1 --trace-faces "$@" > recordings/comms/check.log 2>&1
grep -aE 'COMMS|SCRIPT ERROR|Parse Error|at: .*pilot_comms' recordings/comms/check.log
grep -aq 'COMMS CHECK: PASS' recordings/comms/check.log
