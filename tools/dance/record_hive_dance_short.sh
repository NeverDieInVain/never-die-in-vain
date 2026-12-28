#!/bin/sh
# THE HIVE DANCE (SHORT): data/cutscenes/$cs.json (tools/dance/gen_hive_dance.py) at 1080x1920, every frame
# saved at full size by the viewer's shot path (--cs-res: the picture at its own size, so the window stays small), then the mp4.
#   sh tools/dance/record_hive_dance_short.sh [workdir]
# X (Twitter) version, 16:9 (the cameras' fov is vertical, so the frame only widens): CS=hive_dance_tw RES=1920x1080 sh tools/dance/record_hive_dance_short.sh deliverables/twitter/hive_dance
here="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$here" || exit 1
G="${GODOT:-$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}"
work="${1:-$here/deliverables/youtube/shorts/hive_dance}"
frames="$work/frames"
res="${RES:-1080x1920}"
cs="${CS:-hive_dance_short}"
mkdir -p "$frames"
N=$(python -I -c "import json;d=json.load(open('data/cutscenes/$cs.json',encoding='utf8'));print(int(round(d['length']*d['fps'])))")
F=$(python -I -c "print(','.join(str(i) for i in range($N)))")
timeout 3000 "$G" --path "$here" --audio-driver Dummy --resolution $(python -I -c "w,h=map(int,'$res'.split('x'));print(f'{w//2}x{h//2}')") --position 1900,300 res://cutscene_viewer.tscn -- --cutscene=$cs --cs-res=$res --cs-shots="$frames" --cs-frames="$F" --cs-ui=off > "$work/record.log" 2>&1
if grep -qE "SCRIPT ERROR|Parse Error" "$work/record.log"; then
	grep -E "SCRIPT ERROR|Parse Error" "$work/record.log" | sort -u | head -8
	echo "RECORD HAD ERRORS"
	exit 4
fi
ffmpeg -y -hide_banner -loglevel error -framerate 30 -i "$frames/${cs}_f%04d.png" -c:v libx264 -crf 18 -preset slow -pix_fmt yuv420p -movflags +faststart "$work/$cs.mp4" || exit 5
cp "$frames/${cs}_f$(printf %04d "${THUMB:-750}").png" "$work/thumbnail.png"
rm -rf "${frames:?}"
ls -la "$work"
echo RECORDED_OK
