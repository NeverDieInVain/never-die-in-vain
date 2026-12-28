#!/usr/bin/env bash
# tools/release/vr_launcher -> tools/release/NDIV-VR.exe (committed, so every build ships the same file: antivirus programs
# trust a file they've seen before). Only needed after an edit to main.c or launcher.rc. Needs Visual Studio's C++ tools.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VCVARS="${VCVARS:-C:\\Program Files\\Microsoft Visual Studio\\2022\\Community\\VC\\Auxiliary\\Build\\vcvars64.bat}"
OBJ="$(mktemp -d)"
trap 'rm -rf "$OBJ"' EXIT
O="$(cygpath -w "$OBJ")"
cat > "$OBJ/build.bat" <<B
@echo off
call "$VCVARS" >nul || exit /b 1
cd /d "$(cygpath -w "$ROOT/tools/release/vr_launcher")" || exit /b 1
rc /nologo /fo "$O\\launcher.res" launcher.rc || exit /b 1
cl /nologo /W4 /O1 /MT /GS /Fo"$O\\main.obj" main.c "$O\\launcher.res" /Fe"$O\\NDIV-VR.exe" /link /SUBSYSTEM:WINDOWS /Brepro user32.lib shlwapi.lib dxgi.lib || exit /b 1
B
MSYS_NO_PATHCONV=1 cmd.exe /c "$O\\build.bat"
cp "$OBJ/NDIV-VR.exe" "$ROOT/tools/release/NDIV-VR.exe"
echo "BUILD VR LAUNCHER: tools/release/NDIV-VR.exe ($(stat -c %s "$ROOT/tools/release/NDIV-VR.exe") bytes)"
