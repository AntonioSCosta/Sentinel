#!/usr/bin/env bash
# Copia (nunca move) os recursos reutilizados para este protótipo, a partir de commits fixos.
# Proveniência e licenças: ver ../ASSETS.md. Corre a partir da raiz do repositório.
set -euo pipefail
DEST="experiments/godot-tribola"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
VAU=da87861   # origin/experiment/godot-vau-live
ENV=abccf15   # origin/art/lusitanian-environment
LOG=b44d7db   # origin/art/roman-logistics
git archive "$VAU" experiments/godot-vau/assets/chars experiments/godot-vau/assets/tex experiments/godot-vau/assets/fonts \
  experiments/godot-vau/shaders | tar -x -C "$TMP"
git archive "$ENV" assets/lusitanian-environment | tar -x -C "$TMP"
git archive "$LOG" assets/roman-logistics/models assets/roman-logistics/manifest.json | tar -x -C "$TMP"
mkdir -p "$DEST/assets/chars" "$DEST/assets/tex" "$DEST/assets/fonts" "$DEST/assets/env" "$DEST/assets/logistics" "$DEST/shaders/vau"
cp -r "$TMP/experiments/godot-vau/assets/chars/." "$DEST/assets/chars/"
cp -r "$TMP/experiments/godot-vau/assets/tex/." "$DEST/assets/tex/"
cp -r "$TMP/experiments/godot-vau/assets/fonts/." "$DEST/assets/fonts/"
cp -r "$TMP/experiments/godot-vau/shaders/." "$DEST/shaders/vau/"
cp -r "$TMP/assets/lusitanian-environment/." "$DEST/assets/env/"
for f in cart ox yoke crate sack_grain amphora_dressel1 wheel; do cp "$TMP/assets/roman-logistics/models/$f.glb" "$DEST/assets/logistics/"; done
cp "$TMP/assets/roman-logistics/manifest.json" "$DEST/assets/logistics/manifest.json"
find "$DEST/assets" "$DEST/shaders" \( -name '*.import' -o -name '*.uid' \) -delete
echo "recursos copiados"
