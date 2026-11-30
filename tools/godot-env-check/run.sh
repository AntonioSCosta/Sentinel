#!/usr/bin/env bash
# Imports the six Lusitanian environment GLBs into Godot 4.7 headless and writes godot-report.json.
#   GODOT=/path/to/Godot_v4.7.2-stable_linux.x86_64 tools/godot-env-check/run.sh
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${GODOT:-godot}"
mkdir -p assets
cp ../../assets/lusitanian-environment/models/*.glb assets/
cp ../../assets/lusitanian-environment/manifest.json assets/
"$GODOT" --headless --path . --import
"$GODOT" --headless --path . --script check.gd
echo "report: $(pwd)/godot-report.json"
