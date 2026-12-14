#!/usr/bin/env sh
# Launches SENTINEL: Eagles' Road — Open World V1. Needs Godot 4.7 on PATH, or GODOT=/path/to/godot.
cd "$(dirname "$0")" || exit 1
exec "${GODOT:-godot}" --path . "$@"
