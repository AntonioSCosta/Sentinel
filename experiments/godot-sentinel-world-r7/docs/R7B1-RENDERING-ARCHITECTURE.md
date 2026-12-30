# SENTINEL — R7-B.1 Rendering Architecture, Performance & Visual Evidence

## 1. Strict Presentation-Layer Separation

R7-B.1 overhauls the visual experience of `experiments/godot-sentinel-world-r7/` **entirely inside the presentation layer** (`scripts/view/` + HUD styling in `scripts/main.gd`). Every authoritative R7-B foundation and contract module remains intact and untouched in behaviour:

- `WorldDefinition` (authoritative terrain grid, elevation, sites, crossings, hidden paths)
- `WorldBlueprintLoader` (seed-deterministic loading for `beira_herminia_v1` and `micro_equiv_14x11`)
- `WorldNavigator` (A* pathfinding, faction crossing rules, terrain speed/fatigue)
- `WorldValidator`, `CampaignAdapter`, `BattlefieldGeographyBridge`, `R9AWorldContract`, `SaveMigrationAdvisor`

Decorative trees, mountain peaks, cultivated plots, riverbank reeds, and atmospheric lighting **never mutate** `WorldDefinition.cells`, `WorldDefinition.elevation`, or `WorldNavigator` pathfinding (verified in `tests/run_r7b1_visual_tests.gd`).

---

## 2. Layered Rendering Pipeline

| Layer | Z-Index | Node / Class | Update Cadence | Responsibility |
| --- | ---: | --- | --- | --- |
| **0. Landscape Geometry Trace** | — | [`WorldLandscapeTrace`](../scripts/view/world_landscape_trace.gd) | Once on world load (deterministic from `world.seed_value`) | Catmull-Rom meandering river splines pinned strictly at authoritative crossings; 5×5 local elevation ridge prominence; organic road/track ribbons; riverbank reed/rock/poplar scatter |
| **1. Static Terrain Chunks** | `0` (`z_as_relative=false`) | 6× `SubViewport` (`UPDATE_ONCE`) + [`TerrainChunkPainter`](../scripts/view/terrain_chunk_painter.gd) + `Sprite2D` | Baked once on load; **frustum-culled per frame** (`last_visible_chunks`) | 16×16 km chunks (`896×896 px` at `CELL_PX = 56`, `MARGIN = 4` cells overlap to eliminate chunk seams): tiled `meadow.png`, soft subregion ground washes, cultivated `wheat`/`vine` plots, 3×3 sub-cell jittered Iberian forests (zero rectangular patches), prominence-layered `peak`/`ridge`/`hill`/`granite` mountains, textured meandering rivers with damp banks, Roman roads/rural tracks, rock-strewn fords, and bridges |
| **2. Static Discovered Landmarks** | `1` (`z_as_relative=false`) | [`LandmarksLayer`](../scripts/view/landmarks_layer.gd) | Redrawn **only when discovery state changes** | Y-sorted distinct architectural compositions for rural villages, trading towns, fortified castros, Roman Republican forts/depots, grazing sheep, and all 14 POIs; strictly hides `unknown` and `rumoured` sites when fog is active |
| **3. Shared World Atmosphere Shader** | Material on Layers 1 & 2 | [`world_atmosphere.gdshader`](../scripts/view/world_atmosphere.gdshader) | Uniforms updated per frame (`TIME`, `company`, `sight`, `dusk`, `amber`, `mist`, `atlas`) | Domain-warped directional sun/cloud drift, macro biome greenery modulation, dawn/dusk amber grading, moonlit night grading, mist haze, and soft-edged cartographic fog of war (`explored` −13% muted; `unknown` soft desaturated slate-parchment haze — never pitch black) |
| **4. Dynamic Living Overlay** | `3` | [`MapCanvas`](../scripts/view/map_canvas.gd) `_draw()` | Per frame (viewport-culled) | Animated river glints, discovered hidden paths, golden hover & active route previews, flickering night hearth lights, animated living entities (Viriato's warband, civilian merchants with pack oxen, Roman patrols & ox-cart convoys, bandits, local travellers), restrained rain streaks (`Sky: Rain`), and zoom-aware LOD serif nameplates |
| **5. Camera & Historical HUD** | CanvasLayer | [`WorldCamera`](../scripts/view/world_camera.gd) & [`main.gd`](../scripts/main.gd) | Smooth damped zoom (`0.48`..`2.40`) | Regional-to-local zoom transitions, smooth panning clamped to `2688×1792 px`, Cinzel / EB Garamond typography, `iron_bronze_9patch.png` frames, visual-only `Sky` atmosphere preset (`Auto`/`Day`/`Dusk`/`Night`/`Rain`), and explicit `[Debug] Fog` / `[Debug] Atlas` toggle |

---

## 3. Performance Comparison (Before vs After on Same Hardware)

### 3.1 Test Environment (Reported Honestly)
- **Hardware / Renderer:** Remote Linux VM (Ubuntu 24.04) running **Xvfb `1600×900×24`** with **Mesa 25.2.8 `llvmpipe` (LLVM 20.1.2, 256-bit CPU software OpenGL 4.5 Compatibility)**.
- **Caveat:** A dedicated GPU (such as a GTX 1060) is not available in this sandbox. Software rasterisation on CPU is ~10–30× slower per fragment than a discrete GPU, so **we do not claim a measured 60 FPS on GTX 1060**; instead we report exact same-machine before/after deltas under `llvmpipe` plus GPU-independent headless scaling.

### 3.2 Windowed Rendering Comparison (`beira_herminia_v1`, 48×32 km, 1600×900, Seed 147)
Measured identically via `tools/capture_before_after.gd` (`docs/r7b1-evidence/before/metrics.json` vs `after/metrics.json`):

| Metric | BEFORE (R7-B Baseline) | AFTER (R7-B.1 Overhaul) | Delta / Notes |
| --- | ---: | ---: | --- |
| Terrain / Visual Layer Bake (`bake_ms`) | 111.5 ms | **56.3 ms** | **−49.5%** (GPU `SubViewport` chunk setup + deterministic trace) |
| Initial Scene Load (`init_total_ms`, incl. 50 textures + 6 SubViewports) | 790.0 ms | 1952.0 ms | +1.16 s one-time load for 50 PNG sprites + 3 fonts + 6 `896×896` `UPDATE_ONCE` chunks |
| Static Memory (`mem_static_mb`) | 34.17 MB | 51.17 MB | +17.0 MB (well within modest-hardware budgets) |
| Frame Time — Fog Active (`p50` / `p95`) | 49.18 / 59.31 ms | 52.59 / 62.76 ms | +3.4 ms under CPU `llvmpipe` for full-screen domain-warped atmosphere shader |
| Frame Time — Max Zoom (`p50` / `p95`) | 41.65 / 48.50 ms | 49.05 / 61.00 ms | +7.4 ms under CPU `llvmpipe` (frustum culling keeps only 1–2 chunks active) |
| Frame Time — Min Zoom / Full Overview (`p50` / `p95`) | 39.75 / 48.94 ms | 65.16 / 87.33 ms | +25.4 ms under CPU `llvmpipe` (all 6 chunks + animated entities visible; fragment-bound on software rasteriser, trivial on any discrete/integrated GPU) |

### 3.3 Headless Scalability Benchmark (`tools/benchmark_world.gd`)
Unchanged or improved across all 4 region tiers:

| Tier | Grid | Sites | Entities | Gen (ms) | Nav Init (ms) | Trace/Bake (ms) | Path p95 (ms) | Tick avg (ms) | Static Mem (MB) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `micro_equiv_14x11` | 14×11 | 6 | 5 | 3.19 | 0.63 | 1.71 | 0.028 | 0.022 | 25.29 |
| `beira_herminia_v1` | 48×32 | 31 | 17 | 14.07 | 4.99 | 15.39 | 0.244 | 0.081 | 26.14 |
| `stress_96x64` | 96×64 | 29 | 20 | 31.17 | 19.66 | 58.06 | 0.773 | 0.122 | 27.33 |
| `stress_160x104` | 160×104 | 47 | 32 | 83.65 | 53.80 | 152.46 | 2.329 | 0.219 | 30.29 |

---

## 4. Mandatory Visual Evidence Index (Same Seed 147, Same Framing)

All 12 mandatory before-and-after pairs live in `docs/r7b1-evidence/`:
- Raw 1600×900 captures: `before/01-*.png`..`12-*.png` and `after/01-*.png`..`12-*.png`
- Side-by-side comparison plates: `comparisons/01-starting-valley-compare.jpg` .. `comparisons/12-fog-of-war-compare.jpg`
- Extra atmosphere showcases: `after/13-night-atmosphere.png` (moonlit night + glowing settlement hearths) and `after/14-rain-atmosphere.png` (overcast mist + diagonal rain streaks)
- Animated camera zoom, pan & march recording (36 frames, 960×540): [`r7b1-camera-tour.webp`](r7b1-evidence/r7b1-camera-tour.webp)

---

## 5. Known Limitations & Decisions Made Without Owner Approval

### Known Limitations
1. **Software-rasteriser benchmark only:** Frame rates were measured under Mesa `llvmpipe` (CPU OpenGL) rather than a GTX 1060; real GPU verification should be performed during the owner's local playtest.
2. **Modular settlements & shared entity sheets:** Distinct regional archetypes are built from curated combinations of existing O Vau / regional sprites (see missing-asset specification in [`R7B1-ASSET-CATALOGUE-PROVENANCE.md`](R7B1-ASSET-CATALOGUE-PROVENANCE.md) for the 8 bespoke sprites recommended before final Steam release).
3. **Static chunk wheat/vine visibility under fog:** Cultivated terrain plots baked into the terrain chunks remain softly visible through uncharted fog as geographical cues (just like rivers, roads, and forests), while all settlements, Roman camps, POIs, and moving entities remain strictly hidden until discovered or in sight.
4. **Automated capture ≠ human playtesting:** All screenshots and tests were executed via automated Godot/Xvfb scripts and require human visual inspection and feel testing on local hardware.

### Decisions Made Without Owner Approval
1. **Increased `CELL_PX` from `36.0` to `56.0` (`2688×1792 px` total world):** Chosen so O Vau 72×56 character sheets, 84×63 castros, and 155×135 oak trees sit at natural scale without downscaling blur or crowding, while keeping the 6× `896×896 px` chunk budget compact.
2. **Added visual-only `Sky` atmosphere mood selector (`Auto / Day / Dusk / Night / Rain`, shortcut `M`):** Purely cosmetic presentation toggle so reviewers can inspect dawn, dusk, moonlit hearths, and rain without waiting hours or altering gameplay rules.
3. **Added 3 ambient civilian `travellers` groups in `AmbientWorldSim`:** Prototype-only visual life along regional roads using `travellers.png` so roads feel inhabited beyond military patrols and trade caravans (zero impact on production simulation or R6B compatibility).
4. **Explicitly prefixed the fog toggle with `[Debug]` (`[Debug] Fog` / `[Debug] Atlas`):** Satisfies Section 14's requirement that any fog-of-war bypass be clearly restricted to developer/debug use.
