#!/usr/bin/env bash
# Reproduce the Republican legionary (~147 BC) from the CC0 base mesh bundle.
#
#   ./build.sh            # all stages, all nine approval renders
#   ./build.sh stages     # stages 1-3 only (checkpoints + final .blend)
#   ./build.sh renders    # stage 4 only, in three batches
#   ./build.sh stylized   # the current stylized model + three views
#
# Environment:
#   BLENDER             path to the 4.2.9 blender binary
#   LEGIONARY_BUNDLE    human_base_meshes_bundle.blend (CC0, v1.4.1)
#   LEGIONARY_OUT       output directory (default: ./build)
#   LIBS                directory holding the extracted X11 libraries
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BLENDER="${BLENDER:-$HOME/tools/blender-4.2.9-linux-x64/blender}"
OUT="${LEGIONARY_OUT:-$HERE/build}"
LIBS="${LIBS:-$HOME/tools/libs/usr/lib/x86_64-linux-gnu}"
export LEGIONARY_OUT="$OUT"
export LEGIONARY_BUNDLE="${LEGIONARY_BUNDLE:-$HOME/data/base/human-base-meshes-bundle-v1.4.1/human_base_meshes_bundle.blend}"
export LD_LIBRARY_PATH="$LIBS:$HOME/tools/blender-4.2.9-linux-x64/lib/mesa${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

mkdir -p "$OUT"
WHAT="${1:-all}"

run_stage() {
    echo "== $1"
    "$BLENDER" -b --factory-startup --python "$HERE/src/$1.py"
}

if [ "$WHAT" = "stylized" ]; then
    run_stage stylized
    exit 0
fi

if [ "$WHAT" = "all" ] || [ "$WHAT" = "stages" ]; then
    run_stage stage_body
    run_stage stage_garments
    run_stage stage_gear
fi

if [ "$WHAT" = "all" ] || [ "$WHAT" = "renders" ]; then
    # The CPU render farm here needs ~3 min for three frames, so batch them.
    for batch in "0 1 2" "3 4 5" "6 7 8"; do
        echo "== stage_render $batch"
        # shellcheck disable=SC2086
        "$BLENDER" -b --factory-startup --python "$HERE/src/stage_render.py" -- $batch
    done
fi

echo "OK -> $OUT"
