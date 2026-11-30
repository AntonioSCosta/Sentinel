#!/bin/sh
# Copies (never modifies) the CC0 character assets of the Three.js game into the Godot project.
# The .bin files are plain binary glTF 2.0; Godot only needs the .glb extension.
set -e
SRC="$(dirname "$0")/../../../assets/chars"; DST="$(dirname "$0")/../assets/chars"
for f in body anim_ual1 anim_ual2 hair_beard hair_buzzed hair_long; do cp "$SRC/$f.bin" "$DST/$f.glb"; done
for f in body_lusitano body_lusitano_b body_lusitano_c body_lusitano_d body_roman_red body_roman_mail body_velite body_normal body_roughness; do cp "$SRC/$f.jpg" "$DST/$f.jpg"; done
