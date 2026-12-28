#!/usr/bin/env bash
# XINBA'S MOD, BUILT IN: tools/xinba_board.gd in a window, muted, with a user:// folder of its own (APPDATA moved for this run only),
# so his Xinba_*.cfg files and the player's saves are never touched.
#   tools/xinba_board.sh <job> [WxH] [more user args ...]      Log and shots: recordings/xinba_board/<job>_<WxH>/
cd "$(dirname "$0")/.."
source tools/godot_path.sh
job="$1"; size="${2:-1920x1080}"; shift; shift
OUT="recordings/xinba_board/${XB_NAME:-$job}_$size"; mkdir -p "$OUT"
BOX="$PWD/recordings/xinba_board/xb_sandbox/${XB_BOX:-$job}"; [ -n "$XB_KEEP" ] || rm -rf "$BOX"; mkdir -p "$BOX"
APPDATA="$(cygpath -w "$BOX")" timeout "${XB_TIMEOUT:-400}" "$G" $XB_ENGINE --audio-driver Dummy --windowed --resolution "$size" --position 0,0 --path . \
	res://tools/xinba_board.tscn -- --xinba=on --tsfb-stay --xb-job="$job" --xb-out="$OUT" "$@" > "$OUT/log.txt" 2>&1
code=$?
grep -E '^XBBOARD (ok|FAIL|PASS)|SCRIPT ERROR|Parse Error|^ERROR|^WARNING' "$OUT/log.txt" | grep -v "WARNING: Loaded" | sort | uniq -c | sort -rn | grep -vE "XBBOARD ok"
echo "ok lines: $(grep -c "^XBBOARD ok" "$OUT/log.txt")  exit=$code"
