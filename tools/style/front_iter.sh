#!/bin/bash
# THE FRONT, fast look iteration: tools/style/front_iter.sh OUTDIR TAG [--front=off] [--views=noe,high]
G=$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64.exe
cd "$(dirname "$0")/../.."
timeout 120 "$G" --path . --audio-driver Dummy --resolution 1920x1080 -s tools/style/front_iter.gd -- --out="$1" --tag="$2" $3 $4 </dev/null 2>&1 | grep -E "FRONTGPU|FRONT BAND|SHADER ERROR|SCRIPT ERROR|ERROR|error" | grep -v "RID allocations\|PagedAllocator\|ObjectDB" | head -30
