#!/usr/bin/env bash
# Export a disposable review project without disturbing the campaign entry point.
set -eu
cd "$(dirname "$0")/../.."
dest=$(realpath -m "${1:?Supply output directory}")
mkdir -p "$dest"
stage=$(mktemp -d)
cp -R scripts assets data scenes project.godot "$stage/"
sed -e 's!res://scenes/main.tscn!res://scenes/motion_review.tscn!' -e 's/Forward Plus/GL Compatibility/g;s/forward_plus/gl_compatibility/g' -e 's/^config\/name=.*/config\/name="Sentinel | Motion and terrain"/' project.godot > "$stage/project.godot"
sed '/^\[preset.1\]/,$d;s!data/campaign/\*.json!data/campaign/*.json,data/scenarios/*.json!' tools/regional/presets.cfg > "$stage/export_presets.cfg"
godot --path "$stage" --headless --import
godot --path "$stage" --headless --export-release Web "$dest/index.html"
node tools/quality/web.cjs "$dest"
echo "Exported from $stage"
