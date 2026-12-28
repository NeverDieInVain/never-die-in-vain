#!/bin/sh
# THE VOLK DATA: records data/cutscenes/hive_footage.json in a muted window (Movie Maker, frame by frame, so a slow frame costs
# nothing), lays the cockpit over the rookie's shot, mixes the sound (mix_hive_audio.py), then ruins it on purpose: pixelly, fuzzy, low
# res, for the classroom's wall screen (240 x 96, 12 fps).
#   sh tools/cutscene/record_hive_footage.sh [workdir]
# Stops if the run logged a script error: another session's half-saved script can quietly take the BETA out of the picture.
here="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$here" || exit 1
G="${GODOT:-$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}"
work="${1:-$here/deliverables/hive_map/tunnels_v2/footage}"
mkdir -p "$work"
raw="$work/raw.avi"
if [ -z "$SKIP_RECORD" ]; then
rm -f "$raw"
timeout 590 "$G" --path "$here" --audio-driver Dummy --resolution 1280x720 --position 1900,600 --fixed-fps 24 --write-movie "$raw" res://cutscene_viewer.tscn -- --cutscene=hive_footage --cs-movie > "$work/record.log" 2>&1
if grep -qE "SCRIPT ERROR|Parse Error" "$work/record.log"; then
	grep -E "SCRIPT ERROR|Parse Error" "$work/record.log" | sort -u | head -8
	echo "RECORD HAD ERRORS: not making the video"
	exit 4
fi
fi
python -I tools/cutscene/mix_hive_audio.py "$work/mix.wav" || exit 5
ON=$(python -I -c "import json;d=json.load(open('data/cutscenes/hive_footage.json',encoding='utf8'));print('+'.join('between(t,%s,%s)'%(a,b) for a,b in d['cockpit_spans']))")
SUBS=assets/iso/video/src/class_hive.ass
L=$(python -I -c "import json;d=json.load(open('data/cutscenes/hive_footage.json',encoding='utf8'));print(d['length'])")
PLATE="$here/assets/iso/video/src/cockpit_plate.png"
F="[0:v][1:v]overlay=enable='$ON'[c];[c]crop=1280:512,eq=brightness=0.035:contrast=1.15:saturation=0.85:gamma=1.15,boxblur=2:1,scale=480:192:flags=bilinear,tblend=all_mode=average,noise=alls=20:allf=t,scale=240:96:flags=area,fps=12,scale=480:192:flags=neighbor,ass=$SUBS,fade=t=out:st=$(python -I -c "print($L-0.7)"):d=0.6,format=yuv420p[v]"
ffmpeg -y -hide_banner -loglevel error -i "$raw" -loop 1 -i "$PLATE" -i "$work/mix.wav" -filter_complex "$F" -map "[v]" -map 2:a -shortest -c:v libtheora -q:v 5 -c:a libvorbis -q:a 2 -ac 1 -ar 22050 "$here/assets/iso/video/class_hive.ogv" || exit 6
ffmpeg -y -hide_banner -loglevel error -i "$here/assets/iso/video/class_hive.ogv" -c:v libx264 -crf 16 -pix_fmt yuv420p -c:a aac -b:a 128k "$work/class_hive_preview.mp4"
F2="[0:v][1:v]overlay=enable='$ON'[o];[o]crop=1280:512,ass=$SUBS[v]"
ffmpeg -y -hide_banner -loglevel error -i "$raw" -loop 1 -i "$PLATE" -i "$work/mix.wav" -filter_complex "$F2" -map "[v]" -map 2:a -shortest -c:v libx264 -crf 19 -pix_fmt yuv420p -c:a aac -b:a 160k "$work/hive_footage_clean.mp4"
ls -la "$here/assets/iso/video/class_hive.ogv"
echo RECORDED_OK
