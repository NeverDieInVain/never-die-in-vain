#!/usr/bin/env bash
# The LANGUAGE system's test: a dummy language made from the scripts as they are now, then tools/lang_test.gd, headless.
cd "$(dirname "$0")/.."
source tools/godot_path.sh
mkdir -p recordings/lang
python tools/localisation/make_template.py --dummy recordings/lang/fr.po > /dev/null || exit 1
timeout 120 "$G" --headless --audio-driver Dummy --path . res://tools/lang_test.tscn -- --lang-dir="$PWD/recordings/lang" --settings-file="$PWD/recordings/lang/settings.cfg" 2>&1 | grep -E 'PASS|FAIL|LANG|SCRIPT ERROR|Parse Error|ERROR.*lang'
exit "${PIPESTATUS[0]}"
