#!/usr/bin/env bash
# One command for a distribution build of NDIV (encrypted), checked before it is zipped:
#
#   tools/export_release.sh            (exports, verifies, zips builds/NDIV_<version>_win64.zip + builds/ndiv_<version>.pot)
#   tools/export_release.sh --no-zip   (exports and verifies only)
#   tools/export_release.sh --no-test  (skips the regression gate, step 1b)
#   tools/export_release.sh --no-export  (verifies and zips the export already in builds/windows: a check stopped the last run, not the game)
#   tools/export_release.sh --new-base (a whole new pack, made the base of the updates after it: everyone downloads it all)
#   tools/export_release.sh --scan     (sends the exe and dll to VirusTotal, step 6: can't be undone, release builds only)
#
# What it does, in order (any failure stops it, nothing half-made is zipped):
#  1. Preflight: the custom encrypted release template exists; the AES key is configured in
#     .godot/export_credentials.cfg (git-ignored; the key itself also lives outside the repo in
#     your key folder, outside the repo) - checked without ever printing it; the preset still has
#     encrypt_pck / encrypt_directory on and encryption_include_filters="*"; no save / account /
#     key files have crept into res://; the translation template (localisation/ndiv.pot) matches the game's text.
#  2. Stamps the build (tools/stamp_version.sh) and copies project.godot's version into the
#     preset's file/product version (the exe's Windows properties).
#  3. Exports "Windows Desktop" (release template: no debug symbols, scripts as compressed
#     binary tokens, every resource in the pack and its directory AES-256 encrypted).
#  4. Verifies: the exported game boots (headless, its session line, no script errors); the stock
#     Godot (no key) can NOT open the pack; the pack holds no readable source or secret markers.
#     Every mission in CLEAN_RUNS loads, plays a few seconds and quits with exit code 0: 0.7.0 went out corrupting its
#     memory in every mission (0xC0000374 at exit here, a crash while loading for a player, 2026-12-12), and only a
#     release engine does it, so no run from the project shows it. A mod's data, textures and sounds replace the game's
#     (the example mod; tools/mod_media_check.py's test mods).
#  5. Adds LICENSE.txt + LICENSE-CODE-GPL-3.0.txt + CREDITS.txt + CHANGELOG.txt + FAQ.txt + README.txt (starting it, SmartScreen, what a bug report holds, mods), the
#     example mod (mods/example_callsigns.zip, off until ticked) and the modding kit (mods/MODDING_KIT/: the game's
#     models, skeletons and the modders' guide, tools/make_modkit.py; not a mod, the game ignores it), and zips.
#     Copies the kit's ndiv.pot (the version in its header) beside the zip as ndiv_<version>.pot: translators download it
#     on its own (~2 MB, not 4 GB).
#  6. Writes the SHA-256 checksums beside the zip (NDIV_<version>_SHA256.txt) and asks VirusTotal about the exe and dll
#     (tools/release_check.py): by hash only, unless --scan uploads them. A flag is a warning, it never fails the build.
#
# SIZE (the Developer 2026-12-11, the public release's slim-down): the preset's exclude_filter also leaves out pilot
# models nothing loads (assets/pilots/set2, set3, heads, outfits..., set4's halfway files) and the retired intro's rooms
# (assets/lounge/lobby/lobby.glb...): they stay in the repo. Its
# seed is fixed (not 0): the same file then encrypts to the same bytes in every build, so a patch is only what changed.
#
# UPDATES (the Developer 2026-12-26): NDIV.pck stays the base release's (tools/release/patch_base.json, builds/base), and what
# changed since goes beside it as NDIV_patch.pck (tools/patch_pack.py; tools/engine/README.md, "The patch pack"). Everything
# below checks the two together. Two zips: the whole game, and NDIV_<version>_update.zip for players who have the base release or
# any update since. Once the patch passes ~1 GB, make a new base.
#
# Development is untouched: running from the project folder never uses any of this.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1
GODOT="${GODOT:-$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}"
TEMPLATE="C:/Claude Code/godot-src/godot-ndiv-devicelost/bin/godot.windows.template_release.x86_64.exe"
OUT_DIR="${NDIV_OUT_DIR:-builds/windows}"  # (NDIV_OUT_DIR: another folder under the project, for a trial. It is emptied first)
ZIP=1
GATE=1
EXPORT=1
SCAN=0
PATCH=1
for a in "$@"; do
	[ "$a" = "--no-zip" ] && ZIP=0
	[ "$a" = "--no-test" ] && GATE=0
	[ "$a" = "--no-export" ] && GATE=0 && EXPORT=0
	[ "$a" = "--scan" ] && SCAN=1
	[ "$a" = "--new-base" ] && PATCH=0
done

BASE_VER=""
fail() { echo "EXPORT FAIL: $*"; exit 1; }
ok() { echo "  ok  $*"; }

echo "== 1. preflight"
[ -f "$TEMPLATE" ] || fail "the custom encrypted template is missing: $TEMPLATE"
ok "custom release template"
[ -f "native/swarm/bin/swarm_native.windows.template_release.x86_64.dll" ] || fail "the native swarm's release dll is missing: tools/build_native.sh release"
ok "the native swarm's release dll (native/swarm/bin)"
CRED=".godot/export_credentials.cfg"
[ -f "$CRED" ] || fail "$CRED is missing (copy it back from your key folder)"
grep -q -E '^script_encryption_key="[0-9a-fA-F]{64}"' "$CRED" || fail "no 64-hex script_encryption_key in $CRED"
ok "AES-256 key configured (not shown)"
git check-ignore -q "$CRED" || fail "$CRED is not git-ignored"
git ls-files --error-unmatch "$CRED" >/dev/null 2>&1 && fail "$CRED is tracked by git"
ok "key file ignored and untracked"
P0="$(sed -n '/^\[preset.0\]/,/^\[preset.0.options\]/p' export_presets.cfg)"
echo "$P0" | grep -q '^encrypt_pck=true' || fail "encrypt_pck is off"
echo "$P0" | grep -q '^encrypt_directory=true' || fail "encrypt_directory is off"
echo "$P0" | grep -q '^encryption_include_filters="\*"' || fail "encryption_include_filters is not \"*\""
ok "preset: pack + directory encrypted, every file"
STRAY="$(git ls-files | grep -i -E '(^|/)(settings|account|pilots|servers_saved|export_credentials)\.(cfg|json)$|\.env$|api[_-]?key' || true)"
[ -z "$STRAY" ] || fail "possible save / secret files in the repo: $STRAY"
ok "no saves or secrets tracked"
python tools/localisation/make_template.py --check >/dev/null || fail "localisation/ndiv.pot is out of date: run python tools/localisation/make_template.py and commit it"
ok "the translation template matches the game's text"
python tools/mod_changes.py --check || fail "the modders' change list (above). Once a version is out: python tools/mod_changes.py --released <its commit>"
ok "the modders' change list is up to date"

if [ "$PATCH" = 1 ]; then
	BASE_VER="$(python tools/patch_pack.py check | tr -d '\r')"
	[ -n "$BASE_VER" ] || fail "no base pack for the patch (above); --new-base makes a whole new one"
	ok "the base pack for the patch: $BASE_VER"
	[ "$ZIP" = 1 ] && grep -q -F "config/version=\"$BASE_VER\"" project.godot && fail "project.godot still has the base's version, $BASE_VER: its zip would be overwritten. Raise it first"
fi
python tools/patch_pack_test.py >"/tmp/patch_pack_test.txt" 2>&1 || { cat "/tmp/patch_pack_test.txt"; fail "the engine's patch pack test (tools/patch_pack_test.py)"; }
ok "the engine puts a patch over its base, and refuses a wrong or broken one"

echo "== 1b. regression gate (tools/regress.py --all: the whole tier, perf_guard last; --no-test skips it)"
if [ "$GATE" = 1 ]; then
	python tools/regress.py --all | tee "/tmp/export_regress.txt"
	grep -q "^REGRESS: PASS" "/tmp/export_regress.txt" || fail "the regression gate found new failures (above); fix them or add them to data/regress/known.json"
	ok "regression gate"
fi

echo "== 2. version"
VER="$(grep -m1 '^config/version=' project.godot | sed 's/.*="\(.*\)"/\1/')"
[ -n "$VER" ] || fail "no config/version in project.godot"
NUM="$(echo "$VER" | grep -o -E '^[0-9]+\.[0-9]+\.[0-9]+')"
if [ "$EXPORT" = 1 ]; then
bash tools/stamp_version.sh || fail "stamp_version.sh"
sed -i -E "s/^application\/file_version=\".*\"/application\/file_version=\"$NUM.0\"/; s/^application\/product_version=\".*\"/application\/product_version=\"$NUM.0\"/" export_presets.cfg
ok "$VER (file version $NUM.0)"

echo "== 3. export"
mkdir -p "$OUT_DIR" && rm -rf "${OUT_DIR:?}"/*  # (the contents: the folder itself may be held open)
# (the pilots' textures: one shared copy of each ships, tools/pilot_tex.py; the .glb files' own copies stay out)
python tools/pilot_tex.py --check || fail "pilot textures not shared: python tools/pilot_tex.py, then import"
"$GODOT" --headless --audio-driver Dummy --path . --import >/dev/null 2>&1
trap 'python tools/pilot_tex.py --restore' EXIT
python tools/pilot_tex.py --exclude || fail "pilot_tex.py --exclude"
timeout 300 "$GODOT" --headless --audio-driver Dummy --path . -s tools/pilot_tex_check.gd 2>&1 | tee "/tmp/pilot_tex_check.txt" | tail -5
grep -q "^PILOT TEX CHECK: PASS" "/tmp/pilot_tex_check.txt" || fail "a pilot still uses a picture left out of the build (import, then again)"
LOG="$(mktemp)"
timeout 1800 "$GODOT" --headless --audio-driver Dummy --path . --export-release "Windows Desktop" "$OUT_DIR/NDIV.exe" >"$LOG" 2>&1
[ -f "$OUT_DIR/NDIV.exe" ] && [ -f "$OUT_DIR/NDIV.pck" ] || { tail -20 "$LOG"; fail "the export made no NDIV.exe / NDIV.pck"; }
ls "$OUT_DIR"/*.pdb >/dev/null 2>&1 && fail "debug symbols (.pdb) in the build"
ok "exported ($(du -h "$OUT_DIR/NDIV.pck" | cut -f1) pack)"
if [ "$PATCH" = 1 ]; then
	# (the export above is for the exe and the dll: its pack makes way for the base)
	rm -f "$OUT_DIR/NDIV.pck"
	timeout 1800 "$GODOT" --headless --audio-driver Dummy --path . --export-patch "Windows Desktop" "$OUT_DIR/NDIV_patch.pck" --patches "$(cygpath -m "$ROOT/builds/base/NDIV.pck")" >"$LOG" 2>&1
	[ -f "$OUT_DIR/NDIV_patch.pck" ] || { tail -20 "$LOG"; fail "the export made no NDIV_patch.pck"; }
	python tools/patch_pack.py stamp "$OUT_DIR/NDIV_patch.pck" || fail "stamping the patch with its base"
	cp builds/base/NDIV.pck "$OUT_DIR/NDIV.pck" || fail "copying the base pack"
	PMB="$(du -m "$OUT_DIR/NDIV_patch.pck" | cut -f1)"
	ok "the patch on $BASE_VER: $PMB MB"
	[ "$PMB" -gt 1000 ] && echo "  note: the patch is over 1 GB: time for a new base (--new-base)"
fi
else
	[ -f "$OUT_DIR/NDIV.exe" ] && [ -f "$OUT_DIR/NDIV.pck" ] || fail "no export in $OUT_DIR to check"
	[ -f "$OUT_DIR/NDIV_patch.pck" ] && PATCH=1 || PATCH=0
	ok "the export already there, made $(date -r "$OUT_DIR/NDIV.pck" '+%Y-%m-%d %H:%M')"
fi

echo "== 4. verify"
BOOT="$(cd "$OUT_DIR" && timeout 180 ./NDIV.exe --headless --render-thread safe --audio-driver Dummy --quit-after 300 2>&1)"
BOOT_RC=$?
echo "$BOOT" | grep -q "SESSION .*$VER" || { echo "$BOOT" | tail -15; fail "the exported game did not boot to its session line"; }
echo "$BOOT" | grep -q -E "SCRIPT ERROR|Parse Error" && { echo "$BOOT" | grep -E "SCRIPT ERROR|Parse Error" | head; fail "script errors in the exported game"; }
[ "$BOOT_RC" = 0 ] || fail "the exported game crashed as it closed (exit code $BOOT_RC)"
ok "the exported game boots clean"
if [ "$PATCH" = 1 ]; then
	echo "$BOOT" | grep -q "PATCH PACK NDIV_patch.pck on NDIV.pck" || fail "the exported game didn't load its patch: is export_presets.cfg using godot-ndiv-devicelost? (tools/engine/README.md)"
	ok "... with its patch on the base"
fi
# NDIV-VR.exe (tools/release/vr_launcher): starts the NDIV.exe beside it in VR. Here with VR off again: no headset is woken.
cp tools/release/NDIV-VR.exe "$OUT_DIR/" || fail "NDIV-VR.exe (tools/build_vr_launcher.sh)"
VRB="$(cd "$OUT_DIR" && timeout 180 ./NDIV-VR.exe --xr-mode off --headless --render-thread safe --audio-driver Dummy --quit-after 300 2>&1)"
echo "$VRB" | grep -q "SESSION .*$VER" || { echo "$VRB" | tail -15; fail "NDIV-VR.exe didn't start the game"; }
ok "NDIV-VR.exe starts the game"

# Keep the public mission tools outside the encrypted pack. Check the actual shipping
# executable even for --no-zip builds. The helper uses an isolated temporary profile.
python -B tools/make_mission_kit.py --out "$OUT_DIR" || fail "assembling MISSION_KIT"
cp tools/release/AGENTS.md "$OUT_DIR/" || fail "release AGENTS.md"
# (0.7.9: the kit is GAME OPERATIONS': its check-operation.cmd run on the exported game, an example passing and a broken
# copy refused. The old MISSION BUILDER kit's test, tools/test_mission_release.py, stays for the project.)
python -B tools/test_operation_kit.py --kit "$OUT_DIR/MISSION_KIT" || fail "MISSION_KIT check-operation.cmd on the exported game"
ok "MISSION_KIT installed and the exported game checks an operation with it"
# The native swarm (docs/native_swarm.md): its release dll beside the exe (the GDExtension export copies it there,
# the .gdextension inside the encrypted pack points at it), and the game really running the C++ step from it.
NDLL="swarm_native.windows.template_release.x86_64.dll"
[ -f "$OUT_DIR/$NDLL" ] || fail "the native swarm's $NDLL isn't in the build (tools/build_native.sh release; export_presets.cfg)"
ok "the native swarm's dll is in the build"
NAT="$(cd "$OUT_DIR" && timeout 300 ./NDIV.exe --headless --render-thread safe --audio-driver Dummy --fixed-fps 60 -- --debug-scene=destroyer_crowd --swarm=cpp --quit=8 2>&1)"
echo "$NAT" | grep -q "SWARM NATIVE: on" || { echo "$NAT" | grep -E "SWARM|ERROR|SCRIPT" | head; fail "the exported game didn't run the native swarm"; }
echo "$NAT" | grep -q -E "SCRIPT ERROR|Parse Error" && { echo "$NAT" | grep -E "SCRIPT ERROR|Parse Error" | head; fail "script errors in the exported game's native swarm run"; }
ok "the exported game runs the native swarm (the encrypted pack's GDExtension loads)"
# Every mission run ends with exit code 0 (a crash at exit is memory corrupted earlier: on another PC it can come any time).
CLEAN_RUNS="training training_moves hunt_laser_horde hive_landing_horde seawall line_cull incursion"
for m in $CLEAN_RUNS; do
	for i in 1 2; do
		RUN="$(cd "$OUT_DIR" && timeout 300 ./NDIV.exe --headless --render-thread safe --audio-driver Dummy -- --mission=$m --quit=6 2>&1)"
		RC=$?
		echo "$RUN" | grep -q "^LOAD " || { echo "$RUN" | tail -5; fail "$m didn't load in the exported game"; }
		[ "$RC" = 0 ] || fail "$m: the exported game crashed (exit code $RC, run $i; 127 / 139 = memory corrupted)"
	done
done
ok "missions load, play and close with exit code 0, twice each: $CLEAN_RUNS"
# Held out of builds: THE REAVER (Reaver.IN_BUILDS), not even when a launch option asks for one.
if grep -q "^const IN_BUILDS := false" scripts/reaver.gd; then
	RUN="$(cd "$OUT_DIR" && timeout 300 ./NDIV.exe --headless --render-thread safe --audio-driver Dummy -- --mission=training --reaver=150 --reaverlog --quit=8 2>&1)"
	echo "$RUN" | grep -q "^LOAD " || { echo "$RUN" | tail -5; fail "training didn't load for the Reaver check"; }
	echo "$RUN" | grep -q "^REAVER " && fail "THE REAVER is in the exported game (scripts/reaver.gd IN_BUILDS)"
	ok "THE REAVER is held out"
fi
# The way a player runs it: a window, the separate render thread. Text drawn during a load must not race it
# (tools/engine/README.md: the error below is the trace it leaves; 0.7.0 had it, and players' games crashed loading).
# Nor may a script carry on in the wrong thread after a drawn frame (part 3 there): its trace is wrong_thread's.
wrong_thread() { echo "$1" | grep -q "from the main thread" && fail "$2: a script ran on the wrong thread: is export_presets.cfg using the patched engine? (tools/engine/README.md)"; return 0; }
for m in training training_moves; do
	for i in 1 2; do
		RUN="$(cd "$OUT_DIR" && timeout 300 ./NDIV.exe --resolution 960x540 --render-thread separate --audio-driver Dummy -- --mission=$m --loadscreen --quit=6 2>&1)"
		RC=$?
		[ "$RC" = 0 ] || fail "$m in a window: the exported game crashed (exit code $RC, run $i)"
		echo "$RUN" | grep -q "p_image.is_null" && fail "$m in a window: text raced the render thread: is export_presets.cfg using the patched engine? (tools/engine/README.md)"
		wrong_thread "$RUN" "$m in a window"
	done
done
ok "in a window with the separate render thread: exit code 0, no text or thread errors"
# SETTINGS > GRAPHICS > RENDERER (scripts/render_api.gd): DIRECTX 12 by itself (no flag here: this checks the default too),
# then VULKAN. An engine built without DirectX 12 runs on Vulkan and says nothing.
RUN="$(cd "$OUT_DIR" && timeout 400 ./NDIV.exe --resolution 960x540 --render-thread separate --audio-driver Dummy -- --mission=hive_landing_horde --loadscreen --quit=8 2>&1)"
RC=$?
echo "$RUN" | grep -q "^D3D12 " || fail "the game didn't start on DirectX 12: is export_presets.cfg using the engine built with d3d12=yes? (tools/engine/README.md)"
[ "$RC" = 0 ] || fail "hive_landing_horde on DirectX 12: the exported game crashed (exit code $RC)"
wrong_thread "$RUN" "hive_landing_horde on DirectX 12"
ok "a mission loads, plays and closes on DirectX 12, the default"
RUN="$(cd "$OUT_DIR" && timeout 400 ./NDIV.exe --rendering-driver vulkan --resolution 960x540 --render-thread separate --audio-driver Dummy -- --mission=hive_landing_horde --loadscreen --quit=8 2>&1)"
RC=$?
echo "$RUN" | grep -q "^Vulkan " || fail "Vulkan didn't start with --rendering-driver vulkan"
[ "$RC" = 0 ] || fail "hive_landing_horde on Vulkan: the exported game crashed (exit code $RC)"
wrong_thread "$RUN" "hive_landing_horde on Vulkan"
ok "a mission loads, plays and closes on Vulkan"
# The board, PLAYTESTING and flight 2 of a new player's game: nothing held back ("unreleased" in its data/missions file) in them.
CAMP="$(cd "$OUT_DIR" && timeout 240 ./NDIV.exe --headless --render-thread safe --audio-driver Dummy -- --newgame-test=x --campaign-test="$(cygpath -m "${TMPDIR:-/tmp}")" 2>&1)"
echo "$CAMP" | grep -q "^CAMPAIGN TEST: PASS" || { echo "$CAMP" | grep "CAMPAIGN TEST"; fail "the mission board's test (a mission held back still shows?)"; }
ok "the mission board as a new player has it; held-back missions are nowhere"
# SETTINGS > RESET TO DEFAULTS puts back every setting there is (SettingsPage.run_reset_test, its own settings file).
# (in a window, no --render-thread: that flag changes what RENDER THREAD's default looks like)
LANGT="$(mktemp -d)"
python tools/localisation/make_template.py --dummy "$(cygpath -m "$LANGT")/fr.po" >/dev/null || fail "the dummy language (make_template.py --dummy)"
RST="$(cd "$OUT_DIR" && timeout 240 ./NDIV.exe --resolution 960x540 --audio-driver Dummy -- --menu-test="$(cygpath -m "${TMPDIR:-/tmp}")":reset --settings-file=release --lang-dir="$(cygpath -m "$LANGT")" 2>&1)"
echo "$RST" | grep -q "^RESET TEST: PASS" || { echo "$RST" | grep "RESET TEST"; fail "RESET TO DEFAULTS missed a setting"; }
ok "RESET TO DEFAULTS"
# A translation (scripts/lang.gd): read in the exported game, a mission flown in it, closed clean (a language on used to crash the exit).
LNG="$(cd "$OUT_DIR" && timeout 240 ./NDIV.exe --headless --render-thread safe --audio-driver Dummy -- --mission=training --quit=6 --lang=fr --lang-dir="$(cygpath -m "$LANGT")" 2>&1)"
RC=$?
echo "$LNG" | grep -q -E "^LANGUAGE fr: [0-9]{4,} texts" || { echo "$LNG" | grep LANGUAGE; fail "the exported game didn't read a translation"; }
[ "$RC" = 0 ] || fail "with a translation on, the exported game crashed (exit code $RC)"
rm -rf "$LANGT"
ok "a translation is read, and the game closes clean with it on"
# Mods (scripts/mods.gd, docs/MODDING.md): the example mod's data replaces the game's in the encrypted build.
MODT="$(mktemp -d)"
python tools/make_mod_zip.py mods_example/example_callsigns "$MODT/example_callsigns.zip" >/dev/null || fail "make_mod_zip.py"
WANT="$(python -c "import hashlib,sys;print(hashlib.md5(open(sys.argv[1],'rb').read()).hexdigest())" mods_example/example_callsigns/data/player_callsigns.json)"
MODO="$(cd "$OUT_DIR" && timeout 120 ./NDIV.exe --headless --render-thread safe --audio-driver Dummy --quit-after 60 -- --mods-dir="$(cygpath -m "$MODT")" --mods=example_callsigns --mods-probe=res://data/player_callsigns.json 2>&1)"
echo "$MODO" | grep -q "MODS PROBE res://data/player_callsigns.json .*md5 $WANT" || { echo "$MODO" | grep -E "MODS|ERROR" | head; fail "the exported game didn't load the example mod over its own data"; }
rm -rf "$MODT"
ok "a mod's file replaces the game's in the exported build"
# ... and its textures and sounds too: plain files and a Godot export's, in a folder and in a zip (NDIV-39).
MMC="$(python tools/mod_media_check.py --exe "$(cygpath -m "$ROOT/$OUT_DIR/NDIV.exe")" 2>&1)" || { echo "$MMC" | tail -25; fail "the exported game didn't load a mod's textures and sounds over its own (tools/mod_media_check.py)"; }
ok "a mod's textures and sounds replace the game's in the exported build"
for k in "$OUT_DIR"/*.pck; do
	STOCK="$(timeout 60 "$GODOT" --headless --audio-driver Dummy --main-pack "$k" --quit-after 30 2>&1)"
	echo "$STOCK" | grep -q -E "Can't open encrypted pack|Cannot open resource pack" || fail "stock Godot (no key) opened $k: it is NOT encrypted"
done
ok "stock Godot without the key cannot open the pack"
for s in "extends Node" "class_name" "func _ready" "res://scripts" "OPENROUTER" "ELEVENLABS" "MESHY_API" "export_credentials" "duckdns.org/update" ".git/HEAD"; do
	grep -a -q -F "$s" "$OUT_DIR"/*.pck && fail "readable \"$s\" in the pack"
done
ok "no readable source or secret markers in the pack"

if [ "$ZIP" = 1 ]; then
	echo "== 5. zip"
	cp LICENSE.txt LICENSE-CODE-GPL-3.0.txt CREDITS.txt README.txt FAQ.txt CHANGELOG.txt "$OUT_DIR/" || fail "LICENSE.txt / CREDITS.txt / README.txt / FAQ.txt / CHANGELOG.txt"
	cp tools/release/NDIV_VPN_guide.pdf "$OUT_DIR/" || fail "NDIV_VPN_guide.pdf (python tools/vpn_guide.py)"  # (the FAQ points at it)
	mkdir -p "$OUT_DIR/mods" && python tools/make_mod_zip.py mods_example/example_callsigns "$OUT_DIR/mods/example_callsigns.zip" >/dev/null || fail "the example mod"
	python tools/make_modkit.py --out builds/modkit >/dev/null || fail "the modding kit (tools/make_modkit.py)"
	rm -rf "$OUT_DIR/mods/MODDING_KIT" && cp -r builds/modkit/MODDING_KIT "$OUT_DIR/mods/" || fail "copying the modding kit"
	# The shipped template carries the version in its header (a translator's editor shows which release it is from).
	# Only this copy: the repo's localisation/ndiv.pot has none, so make_template.py --check is unaffected.
	sed -i "/^\"Project-Id-Version: /s/Vain/Vain $VER/" "$OUT_DIR/mods/MODDING_KIT/ndiv.pot"
	grep -q -F "\"Project-Id-Version: Never Die in Vain $VER\\n\"" "$OUT_DIR/mods/MODDING_KIT/ndiv.pot" || fail "the version in the translation template's header"
	ok "mods/: the example mod and MODDING_KIT ($(du -sm "$OUT_DIR/mods/MODDING_KIT" | cut -f1) MB)"
	Z="builds/NDIV_${VER}_win64.zip"
	rm -f "$Z"
	# (Python's zipfile: PowerShell's Compress-Archive fails past 2 GB; the encrypted pack doesn't compress, so store it)
	python -c "import sys,os,zipfile as z
out,src=sys.argv[1:3]
with z.ZipFile(out,'w',z.ZIP_STORED,allowZip64=True) as f:
    for d,_,fs in os.walk(src):  # (every folder's files: mods/ and the kit's folders too; a bare write of a folder adds only its name)
        for n in sorted(fs): p=os.path.join(d,n); f.write(p,os.path.relpath(p,src))
print(len(z.ZipFile(out).testzip() or ''))" "$Z" "$OUT_DIR" >/dev/null || fail "zip"
	[ -s "$Z" ] || fail "the zip wasn't made"
	ok "$Z ($(du -h "$Z" | cut -f1))"
	if [ "$PATCH" = 1 ]; then
		U="builds/NDIV_${VER}_update.zip"
		rm -f "$U"
		python tools/patch_pack.py zip "$OUT_DIR" "$U" || fail "the update zip"
		ok "$U ($(du -h "$U" | cut -f1)): for players on $BASE_VER or any update since"
	else
		python tools/patch_pack.py freeze "$OUT_DIR" "$VER" || fail "making this pack the base"
		ok "$VER is the new base: commit tools/release/patch_base.json, keep builds/base"
	fi
	POT="builds/ndiv_${VER}.pot"
	cp "$OUT_DIR/mods/MODDING_KIT/ndiv.pot" "$POT" || fail "the translation template beside the zip"
	ok "$POT (the zip's mods/MODDING_KIT/ndiv.pot: upload it as its own download for translators)"
fi

echo "== 6. checksums and VirusTotal"
CHECK=("$OUT_DIR")
[ "$ZIP" = 1 ] && [ "$PATCH" = 1 ] && CHECK+=(--zip "$U")
[ "$ZIP" = 1 ] && CHECK+=(--zip "$Z" --sums "builds/NDIV_${VER}_SHA256.txt")
[ "$SCAN" = 1 ] && CHECK+=(--upload)
python tools/release_check.py "${CHECK[@]}"
case $? in
	0) ok "VirusTotal: nothing flagged" ;;
	1) echo "  WARNING: an antivirus flags this build (above): report the false positive to it before release" ;;
	*) echo "  note: no full VirusTotal result (above)" ;;
esac
echo "EXPORT PASS: $VER"
echo "  once the upload is live: LATEST = \"$VER\" in tools/master_server/wrangler.toml, then deploy it, so older games say there's an update"
