#!/bin/bash
# WATER look iteration: tools/style/water_iter.sh OUTDIR TAG [extra args: --zone=kitayama --views=noe,high --water=0 --res=potato --nosea]
# (tools/style/water_iter.gd: the terrain and the sea only, fixed cameras, a few seconds a view, WATERGPU per view)
G=$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe
cd "$(dirname "$0")/../.."
timeout 400 "$G" --path . --audio-driver Dummy --resolution 1920x1080 --position 1900,600 -s tools/style/water_iter.gd -- --out="$1" --tag="$2" "${@:3}" </dev/null 2>&1 | grep -E "WATERGPU|WATERBENCH|SHADER ERROR|SCRIPT ERROR|error" | grep -v "RID allocations\|PagedAllocator\|ObjectDB" | head -20
