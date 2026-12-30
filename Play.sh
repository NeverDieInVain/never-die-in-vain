#!/usr/bin/env bash
# Linux source launcher for the native port (the equivalent of Play.bat).
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
GODOT="${GODOT:-$HERE/../godot/editor/Godot_v4.7.2-stable_linux.x86_64}"
RT="--render-thread separate"
if [ -f "$HERE/override.cfg" ] && grep -q 'thread_model=1' "$HERE/override.cfg"; then RT=""; fi
exec "$GODOT" --path "$HERE" $RT "$@"
