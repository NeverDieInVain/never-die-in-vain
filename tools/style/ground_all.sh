#!/usr/bin/env bash
# GROUND (graphics layer 1): every comparison grab for the sheets, into <out>/raw, then the sheets.
#   bash tools/style/ground_all.sh [out]   (default builds/trailer/layer1_ground)
# Each scene is its own short windowed run (1080p native, MSAA 2X, Movie Maker's fixed 60 fps so the
# grabs are the same frozen moment in both looks). Then python tools/style/ground_sheets.py.
set -u
here="$(cd "$(dirname "$0")/../.." && (pwd -W 2>/dev/null || pwd))"
out="${1:-$here/builds/trailer/layer1_ground}"
raw="$out/raw"
shots="$here/tools/style/ground_shots.sh"
mkdir -p "$raw"
# the Developer's two spots (the corridor: the highway's telegraph line; by the works and the start)
bash "$shots" "$raw/road_cockpit" c_road_cockpit 4
bash "$shots" "$raw/base_cockpit" c_base_cockpit 4
# outside at NOE, and the airfield
bash "$shots" "$raw/road_chase" c_road_chase 4
bash "$shots" "$raw/airfield_cockpit" g_pad_y90 4
# from altitude (the layout): the corridor and Kitayama (the zone map's farmland, forest, river)
bash "$shots" "$raw/high_corridor" c_still 4 --zonecam=20,420,700,60,40,-500,1
bash "$shots" "$raw/high_kitayama" g_still 4 --zonecam=20,380,420,90,80,-150,1
# the nearest NOE ground (for the reference foreground crop): Kitayama's farmland by the road
bash "$shots" "$raw/near_ground" g_still 4 --zonecam=64,92,48,100,81,-20,1
# shimmer / tiling at speed: a whole run in each look, consecutive frames pulled from the recording
TRAILER_NATIVE=1 bash "$here/tools/trailer/capture.sh" "$raw/speed" classic 7 \
	--debug-scenes-file=res://tools/style/ground_scenes.json --debug-scene=c_road_chase --gfx=aa:msaa2,res:native --ground=classic
TRAILER_NATIVE=1 bash "$here/tools/trailer/capture.sh" "$raw/speed" painterly 7 \
	--debug-scenes-file=res://tools/style/ground_scenes.json --debug-scene=c_road_chase --gfx=aa:msaa2,res:native --ground=painterly
for look in classic painterly; do
	ffmpeg -loglevel error -y -ss 5.0 -i "$raw/speed/$look.avi" -frames:v 6 "$raw/speed/${look}_%d.png"
done
python "$here/tools/style/ground_sheets.py" "$out"
