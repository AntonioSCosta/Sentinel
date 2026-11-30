# Lusitanian environment — art direction prototype

Branch: `art/lusitanian-environment` (not merged into `main`).
Date: 2026-11-30.
Scope: six vegetation/granite prototypes, Blender sources, engine-independent GLBs, an isolated 60 × 60 m presentation
scene with three tactical framings, an O Vau comparison, and this validation report.

This is a visual-approval prototype, not a battlefield. No production map, simulation, gameplay or Godot branch was
touched, and the Roman logistics pack was read only.

---

## 1. What is on the branch

| Path | What it is |
|---|---|
| `art/blender/lusitanian_environment/src/environment_build.py` | Procedural meshes, numpy PBR textures, `.blend` with the asset bench |
| `art/blender/lusitanian_environment/src/export_environment.py` | One GLB per asset, LOD0 + LOD1 under `env_<id>_LOD0/1` |
| `art/blender/lusitanian_environment/src/ground_texture.py` | Tileable ground colour/normal for the presentation scene |
| `art/blender/lusitanian_environment/src/render_environment.py` | Cycles renders of each asset, its LOD1, and the line-up |
| `art/blender/lusitanian_environment/lusitanian_environment.blend` + `texturas/` | Source scene and the texture files it references |
| `assets/lusitanian-environment/models/*.glb` | Six engine-independent exports (2.31 MiB total) |
| `assets/lusitanian-environment/manifest.json` | Measured manifest: triangles, bounds, pivots, materials, textures, bytes |
| `assets/lusitanian-environment/scene/ground_{color,normal}.jpg` | Ground detail maps for the presentation only (not part of the six) |
| `src/lusitanian-environment/layout.js` | Pure-JS layout: road spline, terrain height, groves, instances, cameras |
| `src/lusitanian-environment/scene.js` | Diorama build, instancing, figures, draft team, O Vau swap |
| `src/lusitanian-environment/figures.js` + `preview.*` + `lusitanian-environment.html` | Isolated Three.js bench page |
| `tools/lusitanian-assets.mjs` | Texture post-process, measurement, manifest, `--check` gate |
| `tools/godot-env-check/` | Godot 4.7 headless import harness (`run.sh`, `check.gd`) |
| `production/qa/evidence/lusitanian-environment/` | Blender asset renders, scene renders, Godot report |

The six assets are original, CC0, generated in Blender 5.3 from numpy-synthesised textures. No scans, no third-party
texture files.

---

## 2. Art direction

The target is a stylised-realistic tactical diorama with recognisable Iberian landscape, read from 15–80 m and under
the game's late-afternoon light. The silhouette rules that drove the models:

- **Cork oak**: short, heavy, irregular trunk; broad dome of dark, dense leaf sprays. The canopy is the read at
  distance, not the leaves.
- **Iberian oak**: smaller, lighter, more open crown and a visible branched structure, so the two oaks separate in
  silhouette and not only in colour.
- **Heather**: low grey-green mound with purple flower spikes — a patch, not a bush.
- **Bracken**: a rosette of arching fronds, yellow-green, legible against grass.
- **Granite**: blocky, lichen-speckled masses; the outcrop is a stepped tor with a leaning slab, not a pile of spheres.

Palette: dry straw and olive ground, dark cork-oak green, grey granite with pale lichen, muted purple in the urzal.
The ground uses a tileable detail texture (dried grass, soil, grit, pebbles) at 6 m repeat under vertex-coloured
terrain, so tactical distance is not a flat green field.

---

## 3. Assets — measured

All numbers come from `tools/lusitanian-assets.mjs --check` reading the exported GLBs.

| Asset | LOD0 tri | LOD1 tri | Footprint (m) | Height (m) | GLB |
|---|---:|---:|---|---:|---:|
| Cork oak | 1 503 | 404 | 8.12 × 8.38 | 10.23 | 329 KB |
| Iberian oak | 828 | 336 | 7.57 × 5.86 | 5.72 | 277 KB |
| Heather | 540 | 160 | 1.77 × 1.42 | 1.21 | 120 KB |
| Bracken | 240 | 96 | 1.16 × 1.24 | 0.76 | 93 KB |
| Granite boulder | 1 280 | 320 | 1.43 × 1.81 | 1.73 | 777 KB |
| Granite outcrop | 2 240 | 560 | 4.40 × 2.96 | 2.56 | 821 KB |
| **Total** | **6 631** | **1 876** | | | **2 417 064 B (2.31 MiB)** |

Sizes are real-world metres at scale 1:1; heights are measured from the ground pivot (y = 0), not authored constants.
The granite files are the largest because they carry a 1024² colour and normal map each, not because of triangles.

**Conventions** (also in the manifest): metres, +Y up, ground pivot at the footprint centre, both LODs in the same
GLB, no glTF extensions, one or two materials per mesh and no per-instance data.

---

## 4. Materials and textures — measured

Five materials, ten textures, shared by family:

| Material | Used by | Base colour | Normal | Alpha | godot |
|---|---|---|---|---|---|
| `M_env_bark_cork` | cork oak | 512×512 JPEG | 512×512 JPEG | opaque | StandardMaterial3D, cull back |
| `M_env_bark_oak` | Iberian oak | 512×512 JPEG | 512×512 JPEG | opaque | StandardMaterial3D, cull back |
| `M_env_leaves` | both oaks | 1024×512 PNG | 1024×512 JPEG | MASK 0.4, double-sided | alpha scissor, cull disabled |
| `M_env_understory` | heather, bracken | 1024×512 PNG | 1024×512 JPEG | MASK 0.4, double-sided | alpha scissor, cull disabled |
| `M_env_granite` | boulder, outcrop | 1024×1024 JPEG | 1024×1024 JPEG | opaque | StandardMaterial3D, cull back |

`M_env_leaves` and `M_env_understory` replace the old O Vau approach of one flat leaf texture per prop: two textures
now cover four assets and both oaks. The alpha-tested PNGs are the only textures with an alpha channel; everything
else is JPEG.

**Why alpha-mask and not blended transparency:** MASK keeps foliage out of the transparent queue (no per-frame depth
sorting of 700 shrubs), works with the shadow pass, and imports into Godot as `alpha_scissor`. Cards are modelled
double-sided (front and back quads) so lighting is correct even where a renderer ignores material double-sidedness.

---

## 5. LOD quality

| Asset | LOD0 → LOD1 tri | Bounds delta (max axis) | Note |
|---|---:|---:|---|
| Cork oak | 1 503 → 404 (−73 %) | 8.4 % | LOD1 keeps the dome and trunk silhouette |
| Iberian oak | 828 → 336 (−59 %) | 17.5 % | open crown collapses more than the cork oak |
| Heather | 540 → 160 (−70 %) | 22.2 % | worst case: fewer cards change the clump outline |
| Bracken | 240 → 96 (−60 %) | 11.6 % | fronds keep their spread |
| Boulder | 1 280 → 320 (−75 %) | 4.0 % | decimated shell, same silhouette |
| Outcrop | 2 240 → 560 (−75 %) | 9.1 % | slabs stay separated |

Bounds delta is the percentage difference of the largest AABB axis between LOD0 and LOD1 — a geometric check, not a
perceptual one. Heather at 22.2 % is the one that can pop at the switch; it is a 1.2 m plant, so the pop is small in
screen terms. Suggested switch distances (assumption, not measured): trees at 45 m, outcrop at 35 m, boulder at 25 m,
heather/bracken at 18 m. These need a screen-space or distance test in Godot before being treated as final.

---

## 6. Alpha and shadow cost

Measured:

- 2 of 5 materials are alpha-tested; 4 of 6 assets use them (both oaks, heather, bracken).
- Foliage cards are 4–6 triangles per card; the cork oak is 1 503 triangles in total, so the alpha surface is small
  relative to a scanned tree.
- In the presentation, the sun is a 2048² shadow map over 172 m; foliage casts shadows with the alpha clip active.
  Draw calls stay at 294 for the whole scene (12 skinned figures included).

Assumed, not measured:

- Alpha-test overdraw is the main fill-rate cost at close range, not triangle count. The Close view stacks many
  cards against the camera.
- Shadow-map cost of alpha-tested foliage is paid once per frame at 2048²; a smaller map for vegetation would save
  time at the cost of soft shadow edges.
- No GPU timing was possible: this VM renders through software GL, so any frame time here is meaningless.

---

## 7. Godot import results — measured

Harness: `tools/godot-env-check/run.sh` with Godot **4.7.2.stable.official** in `--headless` mode. It imports the six
GLBs, instantiates each scene, walks `env_<id>_LOD0/1`, and records meshes, materials, texture sizes and bounds to
`godot-report.json`.

| Asset | Imported | LOD nodes | Triangles (both LODs) | Materials |
|---|---|---|---:|---|
| Cork oak | yes | `env_cork_oak_LOD0`, `_LOD1` | 1 907 | `M_env_bark_cork`, `M_env_leaves` |
| Iberian oak | yes | `env_iberian_oak_LOD0`, `_LOD1` | 1 164 | `M_env_bark_oak`, `M_env_leaves` |
| Heather | yes | `env_heather_LOD0`, `_LOD1` | 700 | `M_env_understory` |
| Bracken | yes | `env_fern_LOD0`, `_LOD1` | 336 | `M_env_understory` |
| Boulder | yes | `env_granite_boulder_LOD0`, `_LOD1` | 1 600 | `M_env_granite` |
| Outcrop | yes | `env_granite_outcrop_LOD0`, `_LOD1` | 2 800 | `M_env_granite` |
| **Total** | **6/6** | 12 nodes | **8 507** | **5 StandardMaterial3D** |

What Godot built: `M_env_leaves` and `M_env_understory` as `alpha_scissor` with `cull_mode = disabled`; bark and
granite as opaque with back-face culling. Albedo and normal textures survive at their authored sizes (512² and
1024²/1024×512). No import errors, no missing materials, no extension warnings.

**Not verified in Godot:** rendered appearance. The VM has no GPU or display, and `Xvfb`/llvmpipe was not available.
Import correctness is measured; shading, LOD switching and MultiMesh batching in the engine are still to be checked on
a workstation.

---

## 8. Presentation scene — measured

`lusitanian-environment.html`, isolated from the game (no game module imports it). The page draws the same layout data
that a future Blender or Godot staging would use.

Contents (one frame, LOD0):

- 60 × 60 m diorama inside a 156 m apron of the same terrain, so the play area never ends on a cut edge.
- Winding dirt road (graded ruts, earth shoulders) crossing a shallow valley between a granite rise and a wooded rise.
- 55 trees: 37 cork oaks, 18 Iberian oaks, including 7 isolated dehesa oaks in the open.
- 420 heather clumps, 280 bracken, 963 grass tufts, 33 boulders, 4 outcrops.
- 5 Roman legionaries on the road, 7 Lusitanian warriors in cover, and one Roman draft team (cart, yoke, two oxen)
  from the existing logistics pack, read-only.

Measured in the page: **294 draw calls, 732 601 triangles in the frame** (415 715 vegetation, 246 939 figures and
team). Of those draw calls, the 12 skinned figures dominate the count; vegetation is instanced (one `InstancedMesh`
per asset/LOD/mesh) so adding shrubs costs triangles, not calls.

Cameras: **Distant 78 m / 54°**, **Medium 45 m / 36°**, **Close 15 m / 17°**, 38° lens. O Vau's own distant camera is
110 m because it frames a whole valley; this diorama is 60 m, so 78 m was chosen to fill the frame with the play area.
Pitch and lens match O Vau. O Vau comparison swaps the same placements for the old recipe (cylinder trunk,
icosahedron crown, dodecahedron rock, flat green ground) — a same-camera A/B, not a re-creation.

The ground detail maps and the presentation page are scene dressing; they are not part of the six-asset collection and
do not ship inside the GLBs.

---

## 9. Visual coherence at tactical distances

What reads at 78 m (Distant, `scene-distant.jpg`):

- The road is the composition spine, with ruts and irregular shoulders rather than a decal strip.
- Cork-oak crowns merge into a wood edge with a clear silhouette against the pale ground; the isolated oaks break the
  meadow.
- Granite is a place, not props: boulders accumulate on the rise and the tor sits above them.
- The draft team and the legionaries read as a convoy; the Lusitanian figures read as a second, dispersed group.
- The O Vau comparison makes the difference obvious in one toggle: flat ground and geometric crowns versus terrain
  shading, leaf cards and lichen.

Weaknesses at Close (15 m, `scene-close.jpg`):

- Heather is the least convincing asset: the individual foliage cards show, and the clump reads as a mound of cards
  rather than a shrub. The flower spikes help at medium distance only.
- Cork-oak canopies reuse one silhouette with scale/rotation variation; two or three crown archetypes would help.
- The road/ground seam is a hard transition in places; a verge decal or a blended terrain material would soften it.
- Figures are game-scale but the cart's cargo reads as boxes at tactical distance.

---

## 10. Measured vs assumed

**Measured**

- Triangle counts, bounds, pivots, materials, texture sizes, GLB bytes: `tools/lusitanian-assets.mjs --check`.
- Godot 4.7.2 import: nodes, triangle sums, material alpha/cull modes, texture sizes (`godot-report.json`).
- Presentation frame: draw calls and triangles from `renderer.info` (294 / 732 601 at LOD0 Distant).
- Asset dimensions in metres, from the exported geometry.

**Assumed / not measured**

- LOD switch distances and their perceptual pop.
- GPU frame time, fill rate, overdraw, shadow cost — software GL in this VM.
- Godot rendered appearance, MultiMesh batching, and shader compatibility beyond import.
- The cost of the scene at production density; 60 × 60 m is a controlled sample, not a battlefield.

---

## 11. Decisions needed before mass production

1. Approve or redirect the oak silhouettes (and whether two or three extra crown archetypes are worth the budget).
2. Heather: replace the card clump with a modelled low shrub, or accept it as a distance-only plant.
3. Ground: keep the detail-texture approach, or move to a terrain splat/blend with the road as a material layer.
4. LOD policy: confirm switch distances and whether LOD1 should be used for foliage at all (alpha cards decimate poorly).
5. If the answer is yes to the direction, the next step is a single production set (3–4 variants per family) on this
   pipeline — not mass production yet.

---

## 12. Reproduction

```bash
# assets (Blender 5.3; LD_LIBRARY_PATH for the bundled libs)
export LD_LIBRARY_PATH=$HOME/opt/blender-libs/usr/lib/x86_64-linux-gnu
B=$HOME/opt/blender-5.3.0-linux-x64/blender
$B -b --factory-startup -P art/blender/lusitanian_environment/src/environment_build.py -- \
  art/blender/lusitanian_environment/lusitanian_environment.blend art/blender/lusitanian_environment/texturas
$B -b art/blender/lusitanian_environment/lusitanian_environment.blend \
  -P art/blender/lusitanian_environment/src/export_environment.py -- /tmp/env-raw
node tools/lusitanian-assets.mjs /tmp/env-raw
node tools/lusitanian-assets.mjs --check

# evidence renders (Cycles CPU, 24 samples, 900×700)
$B -b art/blender/lusitanian_environment/lusitanian_environment.blend \
  -P art/blender/lusitanian_environment/src/render_environment.py -- /tmp/env-render 24

# Godot import check
GODOT=$HOME/opt/Godot_v4.7.2-stable_linux.x86_64 tools/godot-env-check/run.sh

# presentation
python3 -m http.server 3000 --bind 0.0.0.0
# open http://localhost:3000/lusitanian-environment.html
```
