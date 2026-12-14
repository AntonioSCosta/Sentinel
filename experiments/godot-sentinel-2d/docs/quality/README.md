# Sentinel · Visual quality 0.5

**Art review pending.** Start in `experiments/godot-sentinel-2d`. All commands below use that directory. The campaign still defaults to its V0.4 battle provider. Choose the experimental hybrid option to see the new combat poses.

[Motion recording](motion.mp4) · [Hybrid before](before/combat.mp4) · [Hybrid after](after/combat.mp4) · [O Vau](after/vau.webp) · [Mountain Pass](after/pass.webp) · [Night](after/region3.webp) · [Aftermath](after/region2.webp)

![Review at 1152 × 648](attack.webp)

## Inspect

Open `docs/quality/index.html` locally for recorded comparisons. On Windows run `Review-Visual-V0.5.bat` inside the project with Godot 4.7.2 on PATH or in GODOT_BIN. The launcher offers poses, a hybrid skirmish and the gallery. On other platforms use Godot 4.7.2 directly.

```sh
godot --headless --import
godot --rendering-method gl_compatibility res://scenes/motion_review.tscn
godot --rendering-method gl_compatibility res://scenes/hybrid_combat.tscn
```

Arrows change action, Space pauses, comma and period step 1/30 s, S switches speed, F mirrors, V changes the troop look. The lower comparison shows the previous source cells, excluding the previous renderer's procedural transforms. Compare the two skirmish recordings for the full difference. Viriato retains his own identity.

M cycles through O Vau, Mountain Pass and poses. Drag to pan, scroll to zoom, W changes weather, Esc returns to poses. The pointer places a reference figure on passable terrain to inspect occlusion. This is an art tool. Running the game normally still starts the campaign. For a web review use `bash tools/quality/web.sh /path/to/empty/output` with Node 24, GNU utilities, Godot and matching Web templates, then serve that directory over HTTP. The script prints its temporary staging path.

## Direction

Keep anatomy compact, grounded and readable on rough grass. Separate cloak, shield and silhouette before adding surface marks. Preserve the boot baseline. Keep ground beneath fighters free of tokens and halos. Reserve bright ochre for cloth and lit stone, deep greens for cover, cold blue for open water. Ruins read through missing roofs, quiet negative space and broken courses of stone. Leave open routes between dense patches.

## Antigravity · animation handoff

[Metadata](../../assets/motion/motion.json) · [Source keys](../../tools/quality/keys.cjs) · [Renderer binding](../../scripts/hybrid/warrior_motion.gd)

* Three role sheets, 32 px bodies, 72 × 56 cells, foot pivot (36, 53), nearest sampling, 12 columns, 16 rows per look. Frame row = look × 16 + clip.row. The final row is a shieldless collapse. Viriato uses look 0 or 1 for his two loadouts. Troops retain the four Vau looks. Other roles retain their existing render path.
* Poses use explicit numerical keys for limbs, lean, equipment and hem, rasterised offline with modular Vau parts. Drawn collapse stages replace the upright silhouette. There are repeated holds and shared keys. These are not individually painted full frames. Horizontal mirroring and the existing fighter offsets still apply.
* The metadata uses zero-based frame indices. `ms` describes preview time. `contact = -1` means no event. Use actual simulation timers in play. Wind-up ends immediately before contact. Strike recovery starts at cut 3, heavy 4 or thrust 4. Block recoil starts at 2, parry at 1. Hit, stagger and collapse start at 0. The drop starts on shield loss, with separation at 2, followed by shieldless flight. Collapse settles after 300 ms.
* Throw release uses the observed ammo decrement at frame 4. The full anticipation is available in review. Showing it live requires an earlier presentation signal from Antigravity. No input delay, damage callback or alternate clock was added. Preview-only combinations confer no abilities.

## Freebuff · terrain handoff

* Keep `sentinel.godot2d.scenario/1`, 64 × 40 cells, 16 world pixels per tile, 1024 × 640 bounds. Reuse [the loader](../../scripts/world/scenario_map_loader.gd) and [fixture](../../data/scenarios/mountain-pass-ambush.json) from 16564d5. Keep the grid, elevations, props, exits, preparation anchors and path points authoritative. The only map-model addition is the toolkit's trail array. The viewer imports the fixture without registering a new campaign encounter.
* Duplicate [valley.tres](../../assets/vau/valley.tres) for local density, seed and prop families. Use transparent, bottom-centred scenery in assets/vau. The 512 × 512 detail sheet has four variants across, 128 × 64 centred cells. Rows are earth, shade, flower, dry grit, wet rock, steps, track grit and foam. Ground sits at −10, preparations at −2, bases share Y-sort with troops at 0 and weather sits at 20.
* Paint inside the wet mask, soften banks with dry margins, and keep bridge and ford approaches clear. This painter supports a dry map or one contiguous channel per row with one ford and bridge. A fork or multiple separate crossings need separate spans before use. Roads are visual ribbons, never navigation edits. Group stair tiles into flights and alternate cliff widths around the blocked band. Check heads as well as boots under foliage.
* [Regional cutouts](../../assets/region) are independent transparent PNGs. Reuse the silhouettes as references for exploration props. They are map icons, with no collision implied. The Oxthraca reconstruction is speculative. [Historical register](../HISTORICAL-SOURCES-V3.md) cites Appian, Iberica 58, for the captured town. Its position, appearance and condition in 147 BC remain uncertain. Sanctuary and tomb represent archaeological types. Unassigned grove and granary pieces remain in reserve. The regional layer reads existing exploration, settlement, fatigue, refugee and party reports.

## Reproduction and checks

Fetched V0.4 c019c7b (base), hybrid multi-scenario 6e9e334, toolkit 16564d5, world V3 f1a5f00 and regional art 4188859. Reused the earlier ea26a78 valley painter and original O Vau palettes. The landmark sheet is an earlier image-assisted study with editable extraction script and prompt. No 3D assets or generation credits required.

```sh
npm ci --prefix tools/vau_art
export NODE_PATH="$PWD/tools/vau_art/node_modules"
node tools/quality/bake.cjs
node tools/quality/travellers.cjs
node tools/vau_art/landscape.js
node tools/regional/landmarks.cjs
godot --headless --import
for test in tools/quality/test_motion tools/test_landscape tools/test_integration_2d tools/test_hybrid_combat tests/campaign/run_tests tools/test_open_world_v03; do
  godot --headless -s "$test.gd" || exit 1
done
```

Godot 4.7.2, Node 24, pngjs, sharp, FFmpeg and Chromium were used. Blender and Inkscape were available. Aseprite and Krita were unavailable. Captures used Linux software OpenGL, with WebGL 2 for the viewer check. Windows launcher and GPU performance are untested. Existing tests print resource cleanup warnings and deliberate corrupt-save diagnostics.

| Check | Result |
|---|---|
| Motion sheet geometry and selected event indices | 0 errors |
| Terrain across 24 art seeds plus repeat, dry pass, trail equality and canopy fade | 0 errors |
| 2D integration, hybrid, campaign, transitions | 23/23, 26/26, 68/68, 57/57 |
| Scripted Mode B comparison, seed 147 | Same final statistics and victory at 7.6 simulation seconds |

The tactical stills use a scratch copy of 6e9e334, then the same copy with V0.5 terrain scripts and Vau assets. Run its `tools/capture_2d.gd` with `--ui=0 --cam=512,320,1.42` and scenes `tactical_practice` and `mountain_pass_playtest`. They show terrain under the practice renderer. The hybrid videos use c019c7b and this branch with the same `tools/quality/skirmish.gd` input driver. No units are repositioned. Regional comparisons use `tools/quality/region.gd` on in-memory staging copies with known sites, lighting overrides and a separate punished-village example. They are not player saves.

Capture with a display and an existing destination directory. Use `godot --rendering-method gl_compatibility --resolution 1280x720 --fixed-fps 30 -s tools/quality/skirmish.gd -- /absolute/destination`. Substitute `review.gd` at 1152 × 648 for the pose reel or `region.gd` at 1600 × 900 with `--seed=147` after the destination for regional PNGs. Encode numbered JPEGs at 20 fps. The recordings sample fixed steps and do not measure real-time performance.
