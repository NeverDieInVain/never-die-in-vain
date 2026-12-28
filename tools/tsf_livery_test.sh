#!/usr/bin/env bash
# Liveries and decals on custom TSFs: tools/tsf_livery_test.sh [check|net|shots]   (default: check)
#   check  headless: the wire, saves, decals and paint on four test machines   net  co-op on this PC, with and without the machine
#   shots  windowed, under a minute: pictures into recordings/tsflivery/
# The machines are the game's own F-4 written out as a modder's .glb (tools/tsf_test_glb.gd), in a mod in the temporary folder.
cd "$(dirname "$0")/.."
source tools/godot_path.sh
OUT="$(pwd -W 2>/dev/null || pwd)/recordings/tsflivery"
MODS="$(cygpath -m "${TMPDIR:-/tmp}" 2>/dev/null || echo /tmp)/tsf_livery_mods"  # (no space in it: passed on in one word)
M="$MODS/livery_test"
mk() {  # mk ID EXTRA-JSON ARGS...
	local id=$1 js=$2; shift 2
	mkdir -p "$M/tsf/$id"
	[ -f "$M/tsf/$id/$id.glb" ] || timeout 120 "$G" --headless --audio-driver Dummy --path . -s tools/tsf_test_glb.gd -- "$M/tsf/$id/$id.glb" "$@" 2>&1 | grep "TSF TEST GLB"
	echo "{\"format\": 1, \"id\": \"$id\", \"name\": \"$id\", \"base\": \"f4\", \"model\": \"$id.glb\"$js}" > "$M/tsf/$id/tsf.json"
}
mkdir -p "$M" "$OUT"
touch "$OUT/.gdignore"
echo '{"id": "livery_test", "name": "Livery test", "version": "1", "author": "test", "description": "test", "game_version": "0.7"}' > "$M/mod.json"
mk lv_named ''
mk lv_own ', "materials": "own", "livery_colours": {"red": "none"}' --textured
mk lv_one ', "materials": "own"' --one-material
mk lv_white '' --one-material
mk lv_dense ', "materials": "own"' --one-material --dense
A="--mods-dir=$MODS --mods=livery_test"
case "${1:-check}" in
	check) timeout 420 "$G" --headless --audio-driver Dummy --path . res://tools/tsf_livery_test.tscn -- $A > "$OUT/check.log" 2>&1
		grep -E "^TSF LIVERY|SCRIPT ERROR|^ERROR|Parse Error" "$OUT/check.log"
		grep -q "^TSF LIVERY: PASS" "$OUT/check.log" && ! grep -q "SCRIPT ERROR" "$OUT/check.log" ;;
	net) CUSTOM_MODS="$MODS" CUSTOM_MOD=livery_test CUSTOM_TSF=lv_own OUT="$OUT" tools/decals/net_test.sh custom custom_base ;;
	shots) timeout 58 "$G" --path . --resolution 1280x720 --position 1900,600 --audio-driver Dummy res://tools/tsf_livery_test.tscn -- $A --shots="$OUT" ${2:-} ${3:-} > "$OUT/shots.log" 2>&1
		grep -E "^TSF LIVERY|SCRIPT ERROR|^ERROR" "$OUT/shots.log" ;;
esac
