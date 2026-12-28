#!/usr/bin/env bash
# Renders the trailer's stills (tools/cutscene/gen_trailer_stills.py) to assets/cutscenes/trailer/stills/<id>.png, one muted
# windowed run each (a still needs a window), the last second played live. Usage: render_trailer_stills.sh [id ...]
cd "$(dirname "$0")/../.."
G=$(grep -o '/[^"]*console[^"]*\.exe' tools/godot_path.sh | head -1)
OUT=assets/cutscenes/trailer/stills
TMP=$(mktemp -d)
mkdir -p "$OUT"
ids=("$@")
[ ${#ids[@]} -eq 0 ] && ids=($(ls data/cutscenes/trailer_stills/*.json | xargs -n1 basename | sed 's/\.json$//'))
for id in "${ids[@]}"; do
  mkdir -p "$TMP/trailer_stills"
  timeout 120 "$G" --audio-driver Dummy --path . res://cutscene_viewer.tscn --resolution 1600x900 --position 1900,600 -- \
    --cutscene=trailer_stills/$id --cs-shots="$TMP" --cs-frames=78 --cs-live=1.6 --cs-ui=off > "$TMP/$id.log" 2>&1
  f=$(ls "$TMP"/trailer_stills/*_f0078.png 2>/dev/null | head -1)
  if [ -n "$f" ]; then mv "$f" "$OUT/$id.png"; echo "ok $id"; else echo "FAILED $id"; grep -iE "error" "$TMP/$id.log" | head -3; fi
done
rm -rf "$TMP"
