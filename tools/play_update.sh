#!/usr/bin/env bash
# Update the Developer's Play copy to master, with the regression gate (data/regress/, tools/regress.py).
#
#   tools/play_update.sh            update, import, boot check, then test what changed since Play's old commit
#   tools/play_update.sh --all      the same, with the whole regress tier (as a build runs it)
#   tools/play_update.sh --no-test  update, import and boot check only (no gate)
#   tools/play_update.sh --force    keep the new version even if the gate finds new failures
#
# Steps (memory: play-copy-update): nothing running against Play; reset the engine's churn; fetch master
# and detach to it; --import twice (a third time if the boot check finds a model loading null); boot the
# menu and the iso base headless. Then the gate runs Play's own tools/regress.py IN Play (exactly what the
# Developer will launch), with the baseline kept in the main project. A new failure rolls Play back to
# the commit it was on (re-imported) and exits 1; --force keeps it.
# Prints "PLAY UPDATE: <commit> READY" / "PLAY UPDATE: ROLLED BACK to <commit>" / "PLAY UPDATE: FAIL ..." last.
set -u
MAIN="$(cd "$(dirname "$0")/.." && pwd)"
PLAY="${PLAY:-$(dirname "$MAIN")/Fourth Project Play}"
source "$MAIN/tools/godot_path.sh"
MODE=changed; FORCE=0
for a in "$@"; do
	case $a in
		--all) MODE=all ;;
		--no-test) MODE=none ;;
		--force) FORCE=1 ;;
		*) echo "usage: tools/play_update.sh [--all|--no-test] [--force]"; exit 2 ;;
	esac
done
LOG="$MAIN/recordings/play_update_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$LOG"
fail() { echo "PLAY UPDATE: FAIL $*"; exit 1; }

running=$(powershell -NoProfile -Command "@(Get-CimInstance Win32_Process -Filter \"Name like 'Godot%'\" | Where-Object { \$_.CommandLine -like '*Fourth Project Play*' }).Count" | tr -d '\r')
[ "${running:-0}" = 0 ] || fail "a Godot is running against Play ($running process(es)): close the game first"

imp() {  # imp N: one headless import of Play
	timeout 2700 "$G" --headless --render-thread safe --audio-driver Dummy --path "$PLAY" --import > "$LOG/import$1.log" 2>&1
	echo "  import $1: rc=$?"
}
boot() {  # boot: the menu and the iso base; prints the error count
	timeout 120 "$G" --headless --render-thread safe --audio-driver Dummy --path "$PLAY" --quit-after 600 > "$LOG/boot_menu.log" 2>&1
	timeout 120 "$G" --headless --render-thread safe --audio-driver Dummy --path "$PLAY" res://scenes/chibi_lobby.tscn --quit-after 900 > "$LOG/boot_lobby.log" 2>&1
	cat "$LOG/boot_menu.log" "$LOG/boot_lobby.log" | grep -cE "SCRIPT ERROR|Parse Error|instantiate on a null value"
}
goto() {  # goto REV: Play to REV, imported and boot-checked; prints the boot error count last
	git -C "$PLAY" checkout -q -- . || return 1
	git -C "$PLAY" ls-files --others --exclude-standard | grep -E '\.(uid|ogg\.import)$' | while IFS= read -r f; do rm -f "$PLAY/$f"; done
	# Untracked files the new commit tracks: the engine's .import files are safe to drop, and so is anything the same as
	# the commit's copy (textures an import pulls out of a .glb, made again on every rollback); anything else stops it.
	git -C "$PLAY" ls-tree -r --name-only "$1" > "$LOG/tree.txt"
	git -C "$PLAY" ls-files --others --exclude-standard | grep -Fxf "$LOG/tree.txt" | while IFS= read -r f; do
		case "$f" in *.import) echo "$f";; *) git -C "$PLAY" show "$1:$f" | cmp -s - "$PLAY/$f" && rm -f "$PLAY/$f" || echo "$f";; esac
	done > "$LOG/clash.txt"
	if grep -qv '\.import$' "$LOG/clash.txt"; then
		echo "  untracked files in Play that $1 tracks (move them to Play's _backup_extras/ and rerun):"; grep -v '\.import$' "$LOG/clash.txt" | head -5
		echo "clash"; return 1
	fi
	while IFS= read -r f; do rm -f "$PLAY/$f"; done < "$LOG/clash.txt"
	git -C "$PLAY" checkout -q --detach "$1" || return 1
	imp 1; imp 2
	local e; e=$(boot)
	if [ "$e" != 0 ]; then imp 3; e=$(boot); fi
	echo "$e"
}

PREV=$(git -C "$PLAY" rev-parse HEAD)
git -C "$PLAY" fetch -q "$MAIN" master || fail "fetch"
NEW=$(git -C "$PLAY" rev-parse FETCH_HEAD)
echo "== Play: ${PREV:0:9} -> ${NEW:0:9}  (logs: $LOG)"
errs=$(goto "$NEW" | tee "$LOG/goto.txt" | tail -1)
grep -v '^[0-9]*$' "$LOG/goto.txt"
[ "$errs" = clash ] && fail "stopped before checkout: untracked files in Play clash (list in $LOG/clash.txt); Play still on ${PREV:0:9}"
[ "$errs" = 0 ] || {
	grep -hE "SCRIPT ERROR|Parse Error|instantiate on a null value" -A1 "$LOG/boot_menu.log" "$LOG/boot_lobby.log" | head -8
	fail "the new version doesn't boot cleanly ($errs errors): Play left on ${NEW:0:9}, logs in $LOG"
}
echo "  boot: menu + iso base clean"

if [ "$MODE" != none ] && [ "$PREV" != "$NEW" ]; then
	echo "== regression gate"
	args=(--since "$PREV"); [ "$MODE" = all ] && args=(--all)
	( cd "$PLAY" && REGRESS_BASE="$MAIN/data/regress/baseline.json" python tools/regress.py "${args[@]}" ) 2>&1 | tee "$LOG/regress.txt"
	if grep -q "^REGRESS: PASS" "$LOG/regress.txt"; then
		git -C "$MAIN" add -- data/regress/baseline.json 2>/dev/null
		git -C "$MAIN" diff --cached --quiet -- data/regress/baseline.json || git -C "$MAIN" commit -q -m "Regress baseline: Play at ${NEW:0:9} passed" -- data/regress/baseline.json
	elif [ "$FORCE" = 1 ]; then
		echo "  (--force: keeping ${NEW:0:9} despite the gate)"
	else
		echo "== rolling Play back to ${PREV:0:9}"
		e=$(goto "$PREV" | tail -1)
		echo "PLAY UPDATE: ROLLED BACK to ${PREV:0:9} (the gate found new failures in ${NEW:0:9}; boot errors after rollback: $e)"
		exit 1
	fi
fi
echo "PLAY UPDATE: ${NEW:0:9} READY"
