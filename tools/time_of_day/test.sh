#!/usr/bin/env bash
# TIME OF DAY (custom missions' "time_of_day", scripts/weather.gd), headless and muted: old skies bit for bit as REF's (default: the last commit before it),
# the four times, files, the builder's row. Saves go to OUT/appdata; run.gd refuses to run anywhere else.
#   [REF=<commit>] [SHOTS=1: a window, pictures of the builder] tools/time_of_day/test.sh [outdir]
cd "$(dirname "$0")/../.."
source tools/godot_path.sh
OUT="${1:-recordings/time_of_day}"
mkdir -p "$OUT/appdata"
OUT="$(cd "$OUT" && pwd -W)"
case "$OUT" in ?:/*) ;; *) echo "no output folder"; exit 2;; esac
export APPDATA="$(cygpath -w "$OUT/appdata")" LOCALAPPDATA="$(cygpath -w "$OUT/appdata")"
git show "${REF:-64af61e8c}:scripts/weather.gd" > "$OUT/old_weather.gd"
H=--headless; S=
[ -n "$SHOTS" ] && { H="--resolution 1280x720"; S="--tod-shots=$OUT"; }
timeout 200 "$G" $H --audio-driver Dummy --path . -s tools/time_of_day/run.gd -- --pilot-slots "--tod-dir=$OUT" ${S:+"$S"} < /dev/null > "$OUT/unit.log" 2>&1
grep -E "^TOD|SCRIPT ERROR|Parse Error|SHADER ERROR" -A2 "$OUT/unit.log" | cut -c1-330 | head -${LINES_MAX:-80}
grep -q "^TOD UNIT: PASS" "$OUT/unit.log" && ! grep -qE "SCRIPT ERROR|Parse Error" "$OUT/unit.log"
