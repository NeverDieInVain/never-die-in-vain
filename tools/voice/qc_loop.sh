#!/bin/bash
# Re-roll Gemini QC rejects of generated-pilot takes, a few rounds (tools/voice/pilotgen_qc.mjs + pilotgen.mjs).
#   tools/voice/qc_loop.sh <first REDO list voice:clip,...> <rounds> <room> <log>
# Each round re-records the list with a fresh salt, QCs just those takes, and carries the rejects on.
# Whatever still fails after the last round keeps its latest take (the category stays voiced).
cd "$(dirname "$0")/../.." || exit 1
LIST=$1; ROUNDS=${2:-3}; ROOM=${3:-gemini}; LOG=${4:-/dev/stdout}
for r in $(seq 1 "$ROUNDS"); do
  [ -z "$LIST" ] || [ "$LIST" = "-" ] && break
  n=$(echo "$LIST" | tr ',' '\n' | wc -l)
  echo "ROUND $r: $n takes" >> "$LOG"
  node tools/voice/pilotgen.mjs record --only lines,calmnames,screamnames --redo "$LIST" --salt "$((RANDOM % 90000 + r))" --conc 4 >> "$LOG" 2>&1
  CATS=$(echo "$LIST" | tr ',' '\n' | cut -d: -f2 | sed -E 's/^line_//; s/^(namec|names|name)_.*/\1/; s/^bt_.*/bt/; s/\..*$//' | sort -u | tr '\n' ',' | sed 's/,$//')
  OUT=$(node tools/voice/pilotgen_qc.mjs --only "$LIST" --cats "$CATS" --voices "$(echo "$LIST" | tr ',' '\n' | cut -d: -f1 | sort -u | tr '\n' ',' | sed 's/,$//')" --room "$ROOM" 2>&1)
  echo "$OUT" >> "$LOG"
  LIST=$(echo "$OUT" | grep '^REDO ' | tail -1 | cut -c6-)
done
echo "LEFT ${LIST:--}" >> "$LOG"
