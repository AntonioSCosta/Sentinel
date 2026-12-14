#!/usr/bin/env bash
# Godot 4.7.2 + release templates. Build from the project directory.
set -euo pipefail
out=${1:?Pass an output folder outside the project}
mkdir -p "$out/play" "$out/windows"
out=$(realpath "$out")
scratch=$(mktemp -d)
cp -R assets scripts data scenes contracts project.godot "$scratch"
cp tools/regional/presets.cfg "$scratch/export_presets.cfg"
cp tools/regional/{LEIA-ME,GODOT}.txt "$out/windows/"
cp tools/regional/GODOT.txt "$out/play/"
cp tools/regional/Jogar.bat "$out/windows/"
(
 cd "$scratch"
 sed -i '/^\[application\]/a config/use_custom_user_dir=true\nconfig/custom_user_dir_name="Sentinel-Herminios-Atlas"' project.godot
 sed -i '/^\[display\]/a window/stretch/mode="canvas_items"\nwindow/stretch/aspect="keep"\nwindow/size/window_width_override=1280\nwindow/size/window_height_override=720' project.godot
 sed -i 's/forward_plus/gl_compatibility/g;s/Forward Plus/GL Compatibility/g' project.godot
 godot --headless --import
 godot --headless --export-release Web "$out/play/index.html"
 godot --headless --export-release Windows "$out/windows/Sentinel-Herminios.exe"
)
echo "Temporary export project $scratch"
node tools/regional/web.cjs "$out/play"
