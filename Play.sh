#!/usr/bin/env bash
# Linux source launcher for the native port (the equivalent of Play.bat).
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
GODOT="${GODOT:-$HERE/../godot/editor/Godot_v4.7.2-stable_linux.x86_64}"
exec "$GODOT" --path "$HERE" "$@"
