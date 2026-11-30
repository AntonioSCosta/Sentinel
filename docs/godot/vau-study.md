# Godot feasibility study — «O Vau» (branch `experiment/godot-vau`)

Isolated technology evaluation, **not** an authorised migration. Nothing in the production game, the campaign or the simulator was modified
(`git diff 268488e -- src tools tests index.html` is empty; everything lives in `experiments/godot-vau/`, `docs/godot/` and
`production/qa/evidence/godot-vau/`). Reference checkpoint: `268488e`.

**Legend.** **[M]** measured here, **[A]** assumption or knowledge not verified in this environment, **[X]** not done.
**There is no GPU in this environment.** Both engines were measured on the same 4-core CPU with *software* OpenGL
(Godot: Mesa llvmpipe; Three.js: Chromium SwiftShader). Frame times are therefore only a *relative CPU-side indicator*; they say nothing
about integrated or discrete GPUs, nor about Steam Deck. The 90-second gameplay video mentioned in the brief was **not received** (no
file reached the environment); the "weaknesses" list written in the brief was used as the visual reference instead.

## 1. Phase 1 — feasibility

| Question | Result |
|---|---|
| Godot release | **4.7.2-stable official** (latest stable found by probing the release URLs), downloaded from the official `godot-builds` GitHub release, SHA-512 verified [M]. The cloud network policy blocked the download hosts until `github.com`, `objects.githubusercontent.com`, `release-assets.githubusercontent.com` and `downloads.godotengine.org` were allowed (approved in the environment settings) [M]. |
| Cloud execution | Headless works (`--headless`, no display) [M]. Rendering needs Xvfb + Mesa llvmpipe (OpenGL 4.5, **Compatibility renderer only**); there is no Vulkan ICD, so Forward+/Mobile and their effects (SSAO, SSIL, SSR, volumetric fog, SDFGI, DoF) could **not** be tested [M]. |
| Import/export automation | `godot --headless --path . --import` (12 s for the character set) and `--export-release` for Web, Linux and Windows (≈4.5 s each, no editor, no Windows tooling because `modify_resources=false`) [M]. Exported sizes (Vau prototype incl. 11 MB data): Linux 103 MB, Windows 138 MB, Web 71 MB (`index.wasm` 39.5 MB + `.pck`) [M]. The Linux export was run and rendered the scene [M]; the Web export loads in Chromium with 0 console errors and plays the replay (`tools/web-smoke.mjs`) [M]; the Windows `.exe` was **not run** (no Windows/Wine) [X]. |
| GLB reuse | `body.bin` + `anim_ual1/2.bin` (plain glTF 2.0, CC0 Quaternius) import **unmodified** [M]. `guerreiros.glb` and `casa_redonda.glb` use `EXT_meshopt_compression` + `KHR_mesh_quantization`, which Godot 4.7.2 **refuses to import** [M]; `tools/decompress-glb.mjs` derives plain copies with glTF-Transform `dequantize()` (originals untouched) and those import fine [M]. UAL clips import as Node3D transform tracks (no Skeleton3D in the clip files), so they must be re-keyed onto the body skeleton by bone name (`scripts/retarget.gd`, ~40 lines, same idea as `src/rig.js`) [M]. |
| Licences of reused assets | Quaternius Universal Base Characters and Animation Libraries: CC0 1.0; Poly Haven textures (grass, dry ground, rock, road): CC0; KayKit props: CC0; the roundhouse, warrior adaptations and terrain are project-original (`assets/CREDITS.md`, `art/LICENSES.md`). Nothing with a restrictive licence was added; Godot itself is MIT [A: read from the repo docs, not legal advice]. |
| GDScript vs C# | .NET 8 SDK installs with `apt` and NuGet is reachable from the cloud, so the **mono build of Godot works here**: project build 7 s, headless run OK [M]. Scalar micro-benchmark (20 M `sqrt`): **C# 93 ms vs GDScript 705 ms (≈7.6×)** [M]; this says nothing about real game code. C# would also be the natural home for a ported deterministic simulator (shared with tests); GDScript is faster to iterate in the editor and needs no SDK in CI [A]. The web export is **not available for C# projects** in Godot 4 (as of my knowledge; not re-verified for 4.7) [A]. |
| Desktop export | Windows and Linux export work headless [M]. |
| Steam / Steam Deck | **Not tested** [X]. Assumptions [A]: Linux x86_64 export runs natively on SteamOS; Steamworks via the community GodotSteam extension; Deck-class hardware (1280×800 APU) needs the Compatibility or Mobile renderer and a vegetation/shadow budget that must be measured on the device. |

## 2. Phase 2 — «O Vau» reproduced

`experiments/godot-vau/` is a standalone Godot project. `tools/export-vau.mjs` **imports the game's own modules read-only** and exports:

* the baked **240 × 180 m** terrain grid (433 × 373 heights + kinds) and polylines (road, stream, ford, trails, tors, terraces);
* the ground, water, road and trail meshes exactly as `flora.js` builds them (vertices, normals, vertex colours);
* **10 007** vegetation/rock/wall instances in 18 scatter sets (matrices, colours) and their near/far geometries;
* the 18 baked **troop variants** from `troops.js` (body + outfit kit, skinned) and the 65-bone skeleton;
* a **deterministic replay** of a full battle from the real simulator (`createVauSession`, seed 1, scripted band policy), 981 frames at 5 Hz, 66 Romans + 35 Lusitanians, visibility mask per frame, 147 events. Two runs give the same SHA-1 [M].

The prototype plays that replay: 101 skinned soldiers with the original outfits and UAL animations (retargeted), a port of the view-only formation logic (slots, smoothed facing, per-man pace, gait hysteresis, animation rate matched to ground speed), the roundhouse, the same cameras, a GDScript port of `camera-rig.js` (zoom to cursor, ground grab, bounds, no terrain clipping), sun shadows, fog and the same rings/banner HUD ("faithful" variant). The simulator was **not rewritten**; Godot only renders recorded state.

Faithful-variant calibration: Godot's tonemappers differ from Three's ACES; the best match found by search was Reinhard, exposure 1.2, ambient 1.2, sun 0.9 and saturation 0.65 (mean absolute difference 8.9/255 against Three on one camera) [M]. Evidence: `production/qa/evidence/godot-vau/comparacao-*.jpg` (left Three.js, centre Godot faithful, right Godot presentation).

Not reproduced: the legacy "squeeze" formation compression (needs the nav clearance grid), ghost silhouettes, ground grain texture, the prep-layer overlay, particles, audio.

## 3. Presentation variant (native Godot capabilities)

Addresses each weakness in the brief; tactical readability, troop numbers (101), scale (240 × 180 m) and replay are unchanged.

| Weakness | What the variant does | Honest assessment |
|---|---|---|
| Flat, artificial ground | `shaders/ground.gdshader`: 4 PBR layers (Poly Haven grass/dry/rock/road, colour + normal + roughness) blended by a **splat map built from the tactical terrain kinds**, two tilings per layer, slope-driven rock, wet banks from stream distance, woodland litter, large-scale patchiness; the tactical palette stays as macro tint. | Largest visible improvement. The splat is generated in GDScript at load (2.3 s); it should be baked offline. |
| Repetitive vegetation/rocks | Per-instance random yaw/scale/tilt, clustered boulder outcrops (≈ 5–9 stones per large boulder), a clumped grass-tuft layer (noise-driven, 48 m tiles, visibility range), wind sway weighted by height, per-instance colour variation. | Partial: only 5 tree and 4 rock meshes exist; real variety needs more art (meshes, billboards). |
| Environmental depth/atmosphere | Procedural sky, low warm sun with soft shadows (PSSM 2 splits), exponential aerial-perspective fog, glow, filmic grade, vignette. | Compatibility renderer only: no SSAO/volumetric fog [X]. |
| Unnatural melee positions | Engaged groups form a crescent at the contact line, face the nearest enemy man, stagger and lunge, never closer than 1.1 m to an enemy man. | Visual only (replay state is unchanged); checked on screenshots, not with a metric. |
| Overlapping selection rings | Rings removed. Group pennants appear only when zoomed out; one thin ring for the selected group. | |
| Intrusive centre notifications | Side event feed (top-right), fading; no centre text. | |
| Weak terrain-surface distinction | Splat kinds + road texture + wet/litter overlays + water ripple shader. | |

Code size [M]: presentation-only additions ≈ 130 lines of shader + ≈ 250 lines of GDScript.
**"Easier than in Three.js?" is an assumption [A]**: I did not build this variant in Three.js. Godot provides sky, fog, glow, tonemap/grade, soft shadows, visibility-range LOD and MultiMesh as built-in properties, whereas Three.js needs extra libraries or custom shader/postprocessing code for several of them; but Three.js can do all of it and the game already has a tuned pipeline.

## 4. Phase 3 — native features

* **AnimationPlayer** (used): per-man player with a shared retargeted library, 101 simultaneous; far men are frozen by distance. **AnimationTree** was not needed for this replay-driven view; it would matter for a combat state machine [A].
* **MultiMeshInstance3D + visibility ranges** (used): vegetation in 64 m tiles, near/far LOD by distance, engine frustum culling; replaces the per-frame CPU loop of `Scatter.update`. Result: 98–271 draw calls vs 41–87 in Three.js (more calls, no per-frame JS culling) [M].
* **Lighting/shadows/fog/glow/sky** (used, Compatibility only).
* **Terrain LOD:** core Godot has no heightmap-terrain node with LOD [A]; the exported 66 k-triangle ground mesh was used as is. Third-party terrain plugins exist but were not evaluated [X].
* **Particles** [X], **spatial audio** [X]: not implemented or evaluated.
* **Navigation:** a NavigationMesh was baked from the ground mesh (7 092 polygons, 220–360 ms, same polygon count on repeat bakes) [M], but my path queries returned empty paths, so the comparison with `nav.js` is **inconclusive** (`scripts/nav_test.gd`) [X]. Regardless: the game's A* uses integer terrain/slope costs and fixed tie-breaks pinned by hash tests; native navigation does not implement that cost model, so it must not be assumed deterministic-equivalent [A]. The simulator must keep its own pathing.
* **Visual scene editing / profiler:** the editor GUI could not be used in a headless cloud session [X]. Scenes were built in code. Built-in `Performance` monitors (draw calls, primitives, objects, video memory) were used [M]; the editor profiler/visual profiler were not.
* **Determinism:** rendering is downstream of the replay; Godot physics/navigation are not involved, so the deterministic requirement is preserved by construction [M for this prototype].

## 5. Phase 4 — comparison (equivalent scenes, same cameras and battle times)

Frame time = mean of 24 frames after settling, 1440 × 900, software GL, same 4-core CPU, nothing else running **[M, not representative of GPUs]**.
Draw calls/triangles are each engine's own counters (Godot counts all passes, Three.js `renderer.info`); not strictly comparable.

| Shot | Three.js ms (calls, tris) | Godot faithful ms (calls, prims) | Godot presentation ms (calls, prims) |
|---|---|---|---|
| distante | 656 (87, 378k) | 196 (231, 668k) | 496 (271, 676k) |
| intermedia | 473 (73, 313k) | 157 (159, 545k) | 397 (200, 557k) |
| proxima | 390 (49, 235k) | 125 (126, 496k) | 238 (153, 506k) |
| melee | 333 (41, 216k) | 122 (98, 435k) | 288 (123, 439k) |
| melee-longe | 452 (85, 322k) | 141 (152, 603k) | 370 (194, 627k) |

* Memory [M]: Godot process RSS 541 MB (faithful) / 689 MB (presentation); the whole Chromium process tree for Three.js ≈ 1.23 GB with a 45–84 MB JS heap (different things measured; not equivalent).
* Load [M]: Godot landscape build 0.19 s (faithful) / 2.3 s (presentation: splat generation), troops 0.08 s.
* The ratio (Godot faithful 3.0–3.4× faster than Three.js here) is **CPU rasteriser vs CPU rasteriser**; llvmpipe and SwiftShader differ, so treat it as "no evidence that Godot is slower", not as a speed-up claim [A]. Frame-time *stability* (p95 over mean) was similar in all three: 1.10–1.21 (Three.js), 1.15–1.19 (faithful), 1.11–1.21 (presentation) [M].
* The presentation variant costs ≈ 2–2.5× the faithful variant's frame time in software GL (4-layer ground shader with normal maps, wind, grass) — on a GPU the relative cost is unknown [X]; quality tiers would be needed.

| Axis | Three.js (current) | Godot (this study) |
|---|---|---|
| Visual quality | functional, flat | clearly richer with built-in tools (§3) |
| Asset reuse | native | GLB: needs derived uncompressed copies for 2 files + retarget; JS-built geometry reused via exporter [M]; the exporter couples the presentation to the JS content pipeline [A] |
| Implementation complexity | existing, tuned | new engine, new language, new tooling; simulation stays in JS → needs a replay/state-stream bridge (done offline here; live streaming [X]) |
| Additional maps | procedural JS (`maps/vau.js`) | scene editor + exporter; editor workflow untested here [A] |
| Cloud/CI workflow | npm + Playwright | headless import/export/test all work [M]; needs Godot + export templates (1.3 GB) in CI [M] |
| Automated testing | node:test + Playwright E2E | headless scripts work (`nav_test.gd`, selftest in the combat branch) [M]; no equivalent of the 837-test suite yet |
| Steam deployment | needs a wrapper (Electron/Tauri/WebView) [A] | native Linux/Windows exports [M], Steamworks via extension [A] |
| Migration cost | — | high if the simulator is ported (C# or GDScript + re-pinning all hash tests); low if Godot stays a presentation client over the JS simulator [A] |
| Long-term maintenance | one stack (JS) | two stacks (JS sim + Godot client) or one new stack after a port [A] |

## 6. Recommendation

**Adopt Godot gradually — as a candidate desktop presentation client for the tactical battle — and do not migrate the game, the campaign or the simulator now.** Keep Three.js for the browser demo and the campaign map meanwhile.

Evidence for: a faithful reproduction of the real battle (same terrain, 10 007 instances, 101 original troops, replay from the real simulator) was built, exported for Linux/Windows/Web and automated in the cloud in one session; the presentation variant removes most of the listed weaknesses with little code; C# is available if a port is ever wanted.
Evidence against / unknown: **no GPU, Steam or Steam Deck measurement; no Forward+ features tested; the live bridge to the JS simulator is unbuilt; navigation comparison inconclusive; two GLBs need a conversion step; tree/rock variety is limited by art, not engine; editor ergonomics untested; and "easier than Three.js" is not measured.**

Proposed next steps only if the user wants to continue (each with a go/no-go): (1) benchmark on real desktop GPU and a Steam Deck; (2) define a live state-stream protocol (the replay format is a starting point) and run the JS simulator out of process; (3) CI job for headless import/export; (4) an art pass (more tree/rock variants, terrain materials baked offline). A full migration decision should wait for (1) and (2).

## 7. Reproduce

```sh
node experiments/godot-vau/tools/decompress-glb.mjs     # derived GLBs (meshopt -> plain)
node experiments/godot-vau/tools/export-vau.mjs         # data/vau.json, vau.bin, replay.json
cd experiments/godot-vau && godot --headless --path . --import
xvfb-run godot --rendering-driver opengl3 --path . -- shots=out tag=godot variant=faithful|presentation bench=1
node experiments/godot-vau/tools/capture-three.mjs out --bench    # the same shots from the Three.js game
godot --headless --path . --export-release Linux|Windows|Web
```

Related: the *combat laboratory* (third-person duel) is a different experiment on branch `experiment/godot-combat` (local, unpushed; its self-test passes 37 of 44 checks — see that branch).
