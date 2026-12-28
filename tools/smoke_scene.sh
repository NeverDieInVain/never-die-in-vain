#!/usr/bin/env bash
# Short headless smoke run of a debug scene (muted, no window): prints script errors, grouped.
#   tools/smoke_scene.sh <debug-scene id> [seconds=25]
# Prints "SMOKE <id> exit=<code> errors=<n>" last; any line after "-- errors" is a script error.
cd "$(dirname "$0")/.."
source tools/godot_path.sh
id="$1"; secs="${2:-25}"
out=$(timeout $((secs * 4 + 120)) "$G" --headless --audio-driver Dummy --path . -- --debug-scene="$id" --quit="$secs" 2>&1)
code=$?
errs=$(printf '%s\n' "$out" | grep -E 'SCRIPT ERROR|Parse Error|Invalid call|Invalid access|Nonexistent function|Identifier not found|Compile Error' )
echo "-- errors"
printf '%s\n' "$errs" | grep -v '^$' | sed -E 's/[0-9]+\.[0-9]+//g' | sort | uniq -c | sort -rn | head -15
printf '%s\n' "$out" | grep -E '^\s+at: ' | sort | uniq -c | sort -rn | head -8
n=$(printf '%s\n' "$errs" | grep -vc '^$')
echo "SMOKE $id exit=$code errors=$n lines=$(printf '%s\n' "$out" | wc -l)"
