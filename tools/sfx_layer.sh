#!/bin/bash
# The prologue's paintball sounds from the ElevenLabs layers (tools/sfx_gen.mjs, sound-inbox/sfx_gen/):
#   paint_shot_1..3   a TSF-sized marker: the pneumatic thump pitched down (bigger), the valve hiss under it
#   paint_splat_1..3  the wet burst on a board / the ground
#   popup_clank_1..2  a pop-up target's hinged frame swinging up onto its stop
# into audio/sfx/ (mono 44.1 kHz WAV, peak -2 dBFS). Run from the repo root.
set -e
I=sound-inbox/sfx_gen
O=audio/sfx
for k in 1 2 3; do
  h=$(( (k % 2) + 1 ))
  ffmpeg -v error -y -i $I/pb_thump_$k.mp3 -i $I/pb_hiss_$h.mp3 -filter_complex \
    "[0:a]aresample=44100,asetrate=44100*0.82,aresample=44100,atrim=0:0.7,volume=1.0[a];[1:a]aresample=44100,atrim=0:0.9,adelay=35,volume=0.35[b];[a][b]amix=inputs=2:normalize=0,afade=t=out:st=0.45:d=0.4,dynaudnorm=p=0.8,alimiter=limit=0.79" \
    -ac 1 -ar 44100 $O/paint_shot_$k.wav
  ffmpeg -v error -y -i $I/pb_splat_$k.mp3 -af "aresample=44100,atrim=0:0.7,afade=t=out:st=0.45:d=0.25,dynaudnorm=p=0.8,alimiter=limit=0.79" -ac 1 -ar 44100 $O/paint_splat_$k.wav
done
for k in 1 2; do
  ffmpeg -v error -y -i $I/pb_clank_$k.mp3 -af "aresample=44100,atrim=0:1.3,afade=t=out:st=1.0:d=0.3,dynaudnorm=p=0.8,alimiter=limit=0.79" -ac 1 -ar 44100 $O/popup_clank_$k.wav
done
echo "paintball sounds written to $O"
