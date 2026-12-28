#!/bin/bash
# Fast ground look iteration: tools/style/ground_iter.sh OUTDIR TAG [--classic]
G=$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64.exe
cd "$(dirname "$0")/../.."
timeout 90 "$G" --path . --audio-driver Dummy --resolution 1920x1080 -s tools/style/ground_iter.gd -- --out="$1" --tag="$2" $3 </dev/null 2>&1 | grep -E "GROUNDGPU|SHADER ERROR|SCRIPT ERROR|error" | grep -v "RID allocations\|PagedAllocator\|ObjectDB" | head -12
