#!/usr/bin/env bash
# Verify a split made by tools/split_gd.py against the file as committed at HEAD.
#   tools/split_verify.sh <stem> [ClassName]
# 1. every non-blank line of HEAD:scripts/<stem>.gd is present (sorted multiset compare,
#    ignoring the generated headers);  2. the layer files, the leaf and every script that
#    names the class or the path parse in Godot (tools/parse_check.gd).
set -u
cd "$(dirname "$0")/.."
stem="$1"; cls="${2:-}"
plan="tools/split_plans/$stem.json"
layers=$(python -c "import json,sys;print(' '.join('scripts/$stem'+'_'+l['suffix']+'.gd' for l in json.load(open('$plan'))['layers']))")
tmp=$(mktemp -d)
git show "HEAD:scripts/$stem.gd" | tr -d '\r' | grep -vxE '\s*' | sort > "$tmp/orig"
cat "scripts/$stem.gd" $layers | tr -d '\r' \
  | grep -vE "^## (Part of $stem.gd|Layer [0-9]+ of|Holds no behaviour|object is $stem.gd|SPLIT BY LAYER|This file is the top|  ${stem}_[a-z0-9_]+\.gd|  \(engine base)" \
  | grep -vE "^extends \"res://scripts/${stem}_" | grep -vxE '\s*' | grep -vxE '##' | sort > "$tmp/new"
grep -vxE '##' "$tmp/orig" > "$tmp/orig2"
if diff -q "$tmp/orig2" "$tmp/new" >/dev/null; then echo "LINES OK"; else echo "LINES DIFFER:"; diff "$tmp/orig2" "$tmp/new" | head -20; fi
pat="scripts/$stem\.gd"
[ -n "$cls" ] && pat="$pat|\b$cls\b"
users=$(grep -rlE "$pat" scripts --include=*.gd | grep -vE "^scripts/${stem}(_[a-z0-9]+)?\.gd$" | tr '\n' ' ')
source tools/godot_path.sh
timeout 300 "$G" --headless --path . -s tools/parse_check.gd -- "scripts/$stem.gd" $layers $users 2>&1 \
  | grep -E 'PARSE FAIL|SCRIPT ERROR|Parse Error|SUMMARY' | head -20
rm -rf "$tmp"
