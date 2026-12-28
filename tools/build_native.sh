#!/usr/bin/env bash
# Build the native swarm (native/swarm -> native/swarm/bin/swarm_native.windows.template_{debug,release}.x86_64.dll).
# docs/native_swarm.md. One command after any edit to native/swarm/src (or to the swarm.gd parts it mirrors):
#
#   tools/build_native.sh            both dlls (debug: run from the project / the editor; release: the export)
#   tools/build_native.sh debug      the debug one only (the quick loop while working)
#   tools/build_native.sh release    the release one only
#   tools/build_native.sh clean      drop the object files (a full rebuild next time)
#
# Needs: Python with SCons (pip install scons) and Visual Studio 2022's C++ tools (MSVC; scons finds them itself).
# godot-cpp is fetched once into native/swarm/godot-cpp (git-ignored) at the pinned commit below (the 4.7 API);
# its library is built once per target (a few minutes), after that a swarm edit recompiles in seconds.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NS="$ROOT/native/swarm"
GODOT_CPP_COMMIT="8070599885b6df675fcad033dd032ce44be2b850"  # godot-cpp master 2026-10 (api_version 4.7 supported)
GODOT_CPP_URL="https://github.com/godotengine/godot-cpp.git"
GODOT_CPP_CACHE="C:/Claude Code/godot-src/godot-cpp-cache/godot-cpp"  # (this machine: a local clone, no download)
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 4)}"
WHAT="${1:-both}"

fail() { echo "BUILD NATIVE FAIL: $*"; exit 1; }

python -c "import SCons" 2>/dev/null || fail "SCons is missing: pip install scons"

if [ ! -f "$NS/godot-cpp/SConstruct" ]; then
	SRC="$GODOT_CPP_URL"
	[ -d "$GODOT_CPP_CACHE/.git" ] && SRC="$GODOT_CPP_CACHE"
	echo "== fetching godot-cpp ($GODOT_CPP_COMMIT) from $SRC"
	git clone --quiet --no-checkout "$SRC" "$NS/godot-cpp" || fail "git clone godot-cpp"
	git -C "$NS/godot-cpp" checkout --quiet "$GODOT_CPP_COMMIT" 2>/dev/null || {
		git -C "$NS/godot-cpp" fetch --quiet "$GODOT_CPP_URL" "$GODOT_CPP_COMMIT" && git -C "$NS/godot-cpp" checkout --quiet "$GODOT_CPP_COMMIT"
	} || fail "godot-cpp checkout $GODOT_CPP_COMMIT"
fi
HAVE="$(git -C "$NS/godot-cpp" rev-parse HEAD)"
[ "$HAVE" = "$GODOT_CPP_COMMIT" ] || fail "native/swarm/godot-cpp is at $HAVE, not the pinned $GODOT_CPP_COMMIT (delete the folder and run again)"
touch "$NS/godot-cpp/.gdignore"  # (Godot never scans it: its test project has its own .gdextension)

if [ "$WHAT" = "clean" ]; then
	rm -rf "$NS/src/"*.obj "$NS/godot-cpp/bin" "$NS/godot-cpp/gen" "$NS/godot-cpp/src/"*.obj
	find "$NS/godot-cpp" -name "*.obj" -delete
	echo "BUILD NATIVE CLEAN"
	exit 0
fi

build() {
	local t="$1"
	echo "== $t"
	local t0=$SECONDS
	local out="$NS/bin/swarm_native.windows.$t.x86_64.dll"
	if [ -f "$out" ] && ! ( : >> "$out" ) 2>/dev/null; then
		fail "$out is in use: a running Godot (the game, the editor, a test) has it loaded. Close it and build again."
	fi
	# (--implicit-cache: a no-op build in ~7 s instead of ~45 (SCons re-scanning godot-cpp's 1,000 sources); a new #include in
	# src/ is picked up with "tools/build_native.sh clean" or IMPLICIT=--implicit-deps-changed)
	(cd "$NS" && python -m SCons platform=windows arch=x86_64 target="$t" -j"$JOBS" --implicit-cache --max-drift=1 ${IMPLICIT:-}) || fail "scons target=$t"
	local dll="$NS/bin/swarm_native.windows.$t.x86_64.dll"
	[ -f "$dll" ] || fail "no $dll"
	echo "   $dll ($(( SECONDS - t0 )) s)"
}
case "$WHAT" in
	debug) build template_debug ;;
	release) build template_release ;;
	both) build template_debug; build template_release ;;
	*) fail "unknown target '$WHAT' (debug | release | both | clean)" ;;
esac
rm -f "$NS/bin/"*.lib "$NS/bin/"*.exp
echo "BUILD NATIVE PASS"
