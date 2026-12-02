#!/usr/bin/env bash
# Downloads the CC0 source assets used by this POC.
# Official home: https://quaternius.com  (CC0 1.0 Universal)
# Mirror used here: https://github.com/Dallolz/moorfall-assets (CC0, see LICENSE.md).
set -euo pipefail
BASE=https://raw.githubusercontent.com/Dallolz/moorfall-assets/main
cd "$(dirname "$0")/../assets"
FILES="characters/Superhero_Male.glb characters/Superhero_Female.glb
hair/Hair_Beard.glb hair/Hair_Buzzed.glb hair/Hair_SimpleParted.glb hair/Hair_Long.glb
animations/UAL1.glb animations/UAL2.glb"
for f in $FILES; do
  mkdir -p "$(dirname "$f")"
  [ -f "$f" ] || curl -fL --retry 2 -o "$f" "$BASE/$f"
done
echo "assets ready (CC0)"
