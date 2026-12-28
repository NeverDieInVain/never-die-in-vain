#!/usr/bin/env bash
# "Live flight" clip (2026-10-12): one continuous take from the seat, real HUD and radio, no cuts.
# LASERJAGD assault (debug scene lj_nest, seed 5): the flight together at 'weapons free', DOGE breaks
# forward on the deck at ~550 km/h, the laser warning + chaff, NOE firing passes through the Laser-class
# herd (four down), then at 30 s mortal and a pop-up over the ceiling: LASER IRRADIATION, DESCEND,
# lasered at ~35 s, SIGNAL LOST, the wing screaming, CP's "signal lost".
#   bash tools/trailer/live_flight.sh <out_dir>     -> <out_dir>/live_c.avi (1080p60 native, 42 s)
# Then the edit: source 2.0-42.0 s, 0.5 s fade to black, loudnorm -14 LUFS; 720p two-pass copy for Telegram.
here="$(cd "$(dirname "$0")/../.." && pwd)"
TRAILER_NATIVE=1 bash "$here/tools/trailer/capture.sh" "$1" live_c 42 \
	--debug-scene=lj_nest --auto=live --invuln --tough --live-end=30
