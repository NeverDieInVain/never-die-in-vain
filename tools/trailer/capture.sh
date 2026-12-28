#!/usr/bin/env bash
# Trailer tooling: capture one shot with Godot's Movie Maker (offline-rendered, fixed 60 fps).
#   bash tools/trailer/capture.sh <out_dir> <name> <seconds> [game user args...]
# Writes <out_dir>/<name>.avi (MJPEG + PCM: the engine's own mix; Movie Maker drives the Dummy
# audio driver, so nothing plays on the speakers) and <out_dir>/<name>.log.
# TRAILER_CAST overrides --test-cast (CS:gender[:voice],...; recruit 0 takes the first AI slot flying,
# so a scene with only 02 wants its pilot first, e.g. PEPE:male:chosuke).
# Every run uses test saves (the game args below make Pilots/Game pick test_*.json / test_settings.cfg).
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
source "$here/tools/godot_path.sh"
out="$1"; name="$2"; secs="$3"; shift 3
mkdir -p "$out"
frames=$(python -c "print(int(float('$secs') * 60))")
RES="${TRAILER_RES:-1920x1080}"
# TRAILER_NATIVE=1: record at TRAILER_RES natively (Movie Maker records the project's 1280x720 viewport
# whatever --resolution says): a temporary override.cfg in the project folder for this run only.
ovr=""
if [ "${TRAILER_NATIVE:-0}" = "1" ] && [ ! -e "$here/override.cfg" ]; then
	ovr="$here/override.cfg"
	printf '[display]

window/size/viewport_width=%s
window/size/viewport_height=%s
' "${RES%x*}" "${RES#*x}" > "$ovr"
fi
timeout $(( ${secs%.*} * 30 + 300 )) "$G" --path "$here" --resolution "$RES" --position 40,40 \
	--write-movie "$out/$name.avi" --fixed-fps 60 --quit-after "$frames" \
	-- --gen-wing --no-zero --subs=en --notag --pilot-seed=777 --tsf=v2 \
	--test-head=doge --test-callsign=DOGE --test-look=body:male,voice:hero,name:DOGE \
	--test-cast="${TRAILER_CAST:-APU:male,PEPE:male,KESTREL:female}" \
	--debug-scenes-file=res://tools/trailer/trailer_scenes.json "$@" < /dev/null > "$out/$name.log" 2>&1
rc=$?
[ -n "$ovr" ] && rm -f "$ovr"
echo "exit $rc -> $out/$name.avi"
