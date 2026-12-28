#!/bin/bash
# FARM FIELDS look iteration: tools/style/fields_iter.sh OUTDIR TAG [extra args: --classic --fields=off --views=high,noe]
G=$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64.exe
cd "$(dirname "$0")/../.."
timeout 150 "$G" --path . --audio-driver Dummy --resolution 1920x1080 -s tools/style/fields_iter.gd -- --out="$1" --tag="$2" "${@:3}" </dev/null 2>&1 | grep -E "GROUNDGPU|SHADER ERROR|SCRIPT ERROR|error" | grep -v "RID allocations\|PagedAllocator\|ObjectDB" | head -12
