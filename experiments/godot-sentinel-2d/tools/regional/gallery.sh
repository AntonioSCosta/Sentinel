#!/usr/bin/env bash
# Run after capture.gd, march.gd and export.sh. Keep the original antes.png from f98276f.
set -euo pipefail
out=${1:?Pass web root folder}
zipfile="$out/Sentinel-Herminios.zip"
size=$(stat -c %s "$zipfile")
parts=$(((size+1535999)/1536000))
hash=$(sha256sum "$zipfile" | cut -d' ' -f1)
split -b 1500k -d "$zipfile" "$out/windows-"
sed -e "s/__COUNT__/$parts/g" -e "s/__HASH__/$hash/g" tools/regional/gallery.html > "$out/index.html"
