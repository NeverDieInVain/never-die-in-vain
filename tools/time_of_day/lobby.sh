#!/usr/bin/env bash
# A host primes a rainy-night mission in the base, a guest without the file flies it: the same sky on both. Headless; saves in OUT/appdata.
#   tools/time_of_day/lobby.sh [outdir]
cd "$(dirname "$0")/../.."
source tools/godot_path.sh
OUT="${1:-recordings/time_of_day}"
mkdir -p "$OUT/appdata"
OUT="$(cd "$OUT" && pwd -W)"
case "$OUT" in ?:/*) ;; *) echo "no output folder"; exit 2;; esac
export APPDATA="$(cygpath -w "$OUT/appdata")" LOCALAPPDATA="$(cygpath -w "$OUT/appdata")"
python tools/time_of_day/ops.py "$OUT/ops"
for w in host guest; do timeout 170 "$G" --headless --audio-driver Dummy --path . --render-thread safe -s tools/time_of_day/run.gd -- --pilot-slots --tod-run=lobby --tod-role=$w "--tod-dir=$OUT" "--tod-op=$OUT/ops/coast_night_rain.json" --port=${PORT:-7947} --auto=story --invuln < /dev/null > "$OUT/lobby_$w.log" 2>&1 & done; wait
for w in host guest; do grep -E "^TOD LOBBY|^WEATHER|SCRIPT ERROR" "$OUT/lobby_$w.log" | sed "s/^/$w: /"; done
h="$(grep -m1 '^WEATHER' "$OUT/lobby_host.log")"; g="$(grep -m1 '^WEATHER' "$OUT/lobby_guest.log")"
[ -n "$h" ] && [ "$h" = "$g" ] && [[ "$h" = *grey_night* ]] && echo "TOD LOBBY: PASS" || { echo "TOD LOBBY: FAIL"; exit 1; }
