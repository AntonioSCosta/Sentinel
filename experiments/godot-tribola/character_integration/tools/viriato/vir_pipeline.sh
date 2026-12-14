#!/bin/bash
# cook -> inject -> meta -> stage into the game's local runtime folder
set -e
V=${VIR_WORK:?set VIR_WORK to the work dir with kit/ and ual/ (sentinel-assets viriato_v1/intermediate/p1 + source/ual)}
GD=${GODOT:?set GODOT to the Godot 4.7 binary}
CI=$(cd "$(dirname "$0")/../.." && pwd)
cd $CI/tools/viriato/godot
COOK_WRIST=1 $GD --headless --path . -s cook_viriato.gd -- --glb $V/kit/viriato_v1_kit.glb --extra $V/ual/ual1.glb,$V/ual/ual2.glb --sockets $V/kit/viriato_kit_sockets.json --out $V/clips_v1.json 2>&1 | grep -E "WRIST|RIM|WROTE|ERROR|SCRIPT|error" | grep -v "PagedAllocator\|RID allocations" || true
python3 $CI/tools/lusitanian_heavy/inject_clips.py $V/kit/viriato_v1_kit.glb $V/clips_v1.json $V/viriato_v1_anim.glb | head -1
R=$CI/local/sentinel-assets/viriato_v1/runtime
mkdir -p $R
cp $V/viriato_v1_anim.glb $R/viriato_v1.glb
cp $V/kit/viriato_scabbard.glb $V/kit/LUS-EQ-005_javelin.glb $V/kit/viriato_kit_sockets.json $R/
python3 -c "
import json;d=json.load(open('$V/clips_v1.json'));d.pop('clips');json.dump(d,open('$R/viriato_v1_meta.json','w'))"
echo STAGED
