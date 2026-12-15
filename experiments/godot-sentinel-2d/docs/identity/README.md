# Sentinel · World identity 0.6

Open [index.html](index.html) locally to compare 17 pairs of 1600 × 900 stills and four paired recordings. Drag the divider or use the arrow keys. The films are silent 1280 × 720 encodes at 15 fps. All frames come from the Godot viewport.

[Valley](after/ruins.webp) · [Lookout](after/lookout.webp) · [Atlas](after/atlas.webp) · [Vau](after/panel.webp) · [Skirmish](after/combat.mp4) · [Staged study](after/drill.mp4)

![Oxthraca with the broken granary and hearth](after/court.webp)

## Play locally

Use Godot 4.7.2. Extract the whole ZIP. Run `Review-Visual-V0.6.bat` on Windows with godot.exe beside the launcher, on PATH or in GODOT_BIN. Alternatively, in the folder containing project.godot run the import once and choose a scene.

```sh
godot --headless --import
godot --rendering-method gl_compatibility res://scenes/oxthraca_exploration.tscn
godot --rendering-method gl_compatibility res://scenes/main.tscn
```

Oxthraca is a standalone location visit. Move with WASD or arrows, zoom with the wheel, use E or Space near a find or exit, and press Esc to quit. The campaign retains its own encounter flow and combat version. Its settlement panel keeps the action predicates and puts secondary background under **?**.

## Integration handoff for Claude, Freebuff and Antigravity

All paths below are relative to experiments/godot-sentinel-2d. The branch starts at integration/sentinel-open-world-v06 **c5654c4**. No change to data, simulation, economy, geography or combat balance. No visual acceptance recorded.

* **31e8787** carries the visit files from **ce3c95a**. Skip this checkpoint if the visit is present. Compare the additive camera methods before taking any camera changes. Freebuff owns discovery, collision, state and exits. The scenario and its provisional approval flag remain untouched.
* **2fbac52** and **b04930a** contain the [placement sheet](SIZES.md), import identifiers and art. The only avatar change hides its shadow disc. Keep both gates walkable. The damaged houses are a speculative reconstruction. The south road paint now stops at the last authored waypoint.
* **738be5b** and **e37d51d** affect regional drawing and site controls. The 16 cached regions still come from the 160 × 104 grid. No edits to selection or command handling. Resolve any newer site actions in favour of Claude's predicates. Long rivers deliberately stay close to their simulation cells.
* **b18f2c1** and **1540a57** implement conditional V3 presentation. Keep Antigravity's simulator, all campaign adapters and encounter data. On the V0.6 base the existing timers drive the sprites. The new event path activates on a V3 simulator with anim_event. Viriato, spearmen, legionaries and velites have authored banks. The remaining roles retain procedural animation. Reconcile only the renderer hunks against later V3 work. Do not copy a whole hybrid directory.

### Recreate the V3 test outside any active worktree

From the repository root with both refs fetched, use a fresh temporary directory. The patch checks the exact V3 file context and contains only art, a renderer, pose lookup and the two review tools.

```sh
set -e
p=experiments/godot-sentinel-2d
art=art/sentinel-world-identity-v06
r=$(mktemp -d)
git archive 87ed448 "$p" | tar -x -C "$r"
git diff --binary 87ed448 "$art" -- "$p/assets/motion" "$p/scripts/hybrid/hybrid_renderer.gd" "$p/scripts/hybrid/warrior_motion.gd" "$p/scripts/hybrid/pose_table.gd" "$p/tools/identity/capture.gd" "$p/tools/identity/test_events.gd" > "$r/art.patch"
cd "$r"
git apply --check art.patch
git apply art.patch
cd "$p"
godot --headless --import
godot --headless -s tools/identity/test_events.gd
godot --headless -s tools/test_hybrid_combat.gd
godot --rendering-method gl_compatibility res://scenes/hybrid_combat.tscn
```

### Capture protocol

Run from the Godot folder. Use a fresh writable output directory. Set mode to visit or world in V0.6, combat or drill in the V3 test. For original frames use the same capture tool on c5654c4 for world, 31e8787 for visit and unmodified 87ed448 for combat and drill.

```sh
out=$(mktemp -d)
mode=visit
godot --resolution 1600x900 --fixed-fps 15 --rendering-method gl_compatibility --audio-driver Dummy -s tools/identity/capture.gd -- "$out" "$mode" --seed=147
ffmpeg -f mjpeg -framerate 15 -i "$out/$mode.mjpeg" -vf scale=1280:720 -c:v libx264 -crf 20 -pix_fmt yuv420p -movflags +faststart "$out/$mode.mp4"
```

* World reveals a temporary copy and hides labels for the atlas. Both marches end at Vau [12.5, 8.5]. The visit uses a fresh save. Both walks read the gate stone, cold hearth and old granary at the same positions.
* The V3 skirmish uses matched inputs for 546 simulation ticks at 60 Hz. The first 26 frames play at quarter speed. Final stats and event totals matched, including 31 throw starts, 30 releases, 18 block impacts, 109 fatigue changes and 15 disengagements. This short run had no panic. The separate **drill** places actors in a clearing, manually supplies cue timings and triggers V3 panic and rally in memory. It runs at half speed.
* Verified on Linux with Godot 4.7.2, Compatibility and Mesa llvmpipe. A fresh ZIP extraction imported and launched main, oxthraca_exploration and hybrid_combat in headless mode. No GPU benchmark or Windows test. Campaign 84/84, transitions 57/57, 2D integration 23/23, scenario 22/22, visit 68/68, base combat 26/26, V3 combat 42/42, 24 landscape seeds and zero presentation test errors. Some suites and both V3 skirmish recordings report retained objects or resources on engine shutdown. The transition suite explicitly tests corrupt-save recovery.

### Rebuild artwork in the source checkout

```sh
npm ci --prefix tools/vau_art
export NODE_PATH="$PWD/tools/vau_art/node_modules"
node tools/identity/ruins.cjs
node tools/quality/bake.cjs
godot --headless --import
godot --headless -s tools/quality/test_motion.gd
godot --headless -s tools/identity/test_events.gd
```
