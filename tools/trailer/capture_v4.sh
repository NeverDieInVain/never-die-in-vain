#!/usr/bin/env bash
# Trailer v4: capture one shot with Godot's Movie Maker (offline-rendered, fixed 60 fps, 1080p native).
#   bash tools/trailer/capture_v4.sh <out_dir> <name> <seconds> [game user args...]
# Writes <out_dir>/<name>.avi (MJPEG + PCM: the engine's own mix; Movie Maker drives the Dummy audio
# driver, so nothing plays on the speakers) and <out_dir>/<name>.log.
# Differences from capture.sh (v1-v3): the NON-console exe beside the console one, windowed at
# --position 1900,600 (off the Developer's main work area), the log through --log-file, the current
# default TSF (k89, the Type-89 Kagerou) and the 1080p viewport always (TRAILER_RES to change it).
# TRAILER_CAST overrides --test-cast (CS:gender[:voice],...). v5: TRAILER_SCENE=res://... runs that scene
# instead of the main one (the carrier, the bombardment, the funeral); TRAILER_BARE=1 leaves out the
# flight's args (the wing, the cast, the debug-scenes file) for the lounge and the menu. v6: the game's radio bus
# is muted (--mute-radio: its squelch clicks read as harsh in the edit); TRAILER_RADIO=" " keeps it. Every run uses test saves (the game args
# below make Pilots/Game pick test_*.json / test_settings.cfg); never the real ones.
set -u
here="$(cd "$(dirname "$0")/../.." && pwd)"
source "$here/tools/godot_path.sh"
GW="${G%_console.exe}.exe"  # (the windowed build beside the console one)
[ -x "$GW" ] || GW="$G"
out="$1"; name="$2"; secs="$3"; shift 3
mkdir -p "$out"
frames=$(python -c "print(int(float('$secs') * 60))")
RES="${TRAILER_RES:-1920x1080}"
# Movie Maker records the project's viewport size whatever --resolution says: a temporary override.cfg
# in the project folder for this run only (one capture at a time per checkout).
ovr=""
if [ ! -e "$here/override.cfg" ]; then
	ovr="$here/override.cfg"
	printf '[display]\n\nwindow/size/viewport_width=%s\nwindow/size/viewport_height=%s\n' "${RES%x*}" "${RES#*x}" > "$ovr"
fi
rm -f "$out/$name.log"
BASE=(--gen-wing --no-zero --subs=en --notag --pilot-seed=777 --tsf=k89 --quality="${TRAILER_QUALITY:-native}" --gfx=fps:off
	--test-head=doge --test-callsign=DOGE --test-look=body:male,voice:hero,name:DOGE
	--test-cast="${TRAILER_CAST:-APU:male,PEPE:male,KESTREL:female}"
	--debug-scenes-file=res://tools/trailer/trailer_scenes.json ${TRAILER_RADIO:---mute-radio})
[ -n "${TRAILER_BARE:-}" ] && BASE=(--notag --quality="${TRAILER_QUALITY:-native}" --gfx=fps:off)
timeout $(( ${secs%.*} * 40 + 300 )) "$GW" --path "$here" ${TRAILER_SCENE:-} --resolution "$RES" --position 1900,600 --audio-driver Dummy \
	--write-movie "$out/$name.avi" --fixed-fps 60 --quit-after "$frames" --log-file "$out/$name.log" \
	-- "${BASE[@]}" "$@" < /dev/null > /dev/null 2>&1
rc=$?
[ -n "$ovr" ] && rm -f "$ovr"
echo "exit $rc -> $out/$name.avi ($(du -m "$out/$name.avi" 2>/dev/null | cut -f1) MB)"
