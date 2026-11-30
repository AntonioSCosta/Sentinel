# Godot adoption gate — performance and gameplay quality (branch `experiment/godot-vau-live`)

Follow-up to the Windows playtest of the interactive «O Vau» build (`docs/godot/vau-live.md`). Scope: the presentation client only.
**Unchanged:** the JavaScript simulator, the campaign, Codex's convoy work and `main`. All changes are under `experiments/godot-vau/`,
except this document and `production/qa/evidence/godot-adoption-gate/`.

**Tags:** **[M]** measured here · **[A]** assumption or estimate · **[X]** not done.

**Reference hardware for the measurements:** this cloud container. It has a 4-thread Xeon at 2.3 GHz and **no GPU**: rendering is
Mesa llvmpipe, at about 2 fps.
* **Trustworthy here:** CPU and GDScript costs (headless), bridge and Node costs, draw calls and primitives.
* **Not trustworthy here:** frame rate and GPU time. Those need the hardware runs in §8.

## 1. What the playtest asked, and what changed

| Playtest finding | Change | Status |
|---|---|---|
| Frame-rate stability | Profiler + overlay (§2), animation and shadow LOD, UI without per-frame relayout, shader pre-warm, smooth presentation clock (§3) | CPU side [M]; GPU side needs §8 |
| Control responsiveness | Orders drawn on the ground the same frame (pending → accepted / refused), local pause, round-trip and command→effect measured (§4) | [M] |
| Natural soldier movement | Phase-matched walk/jog/sprint changes with longer blends, smooth clock (no hard snapping between snapshots) (§5) | [M] visually, feel needs playtest |
| Convincing melee, formation identity | Roman close-order block vs Lusitanian loose staggered line at sword distance; casualties at the contact line with the rear rank stepping up; parries, attacks and guard by front ranks; hit reactions (§5) | [M] visually, feel needs playtest |
| Troops hard to tell from terrain | Side-coloured rim and value lift growing with distance; small per-man footprints in side colour from ~45 m (§6) | [M] |
| Group identity, battle status | Compact labels (name + one pip per man, hollow for the fallen), decluttered on screen; status strip; band cards with state (§6, §7) | [M] |
| UI looks like a dev tool | Themed HUD with the game's fonts (Cinzel, EB Garamond), no debug data (F3 holds it), controls behind F1 (§7) | [M] |
| "No large overlapping selection circles" | Rings removed. Selection = gold footprint under each selected man + gold label + highlighted card | [M] |

Before and after: `production/qa/evidence/godot-adoption-gate/compare-0[1-6]-*.jpg`. Both runs use the same scripted player input
(`-- demo=DIR`): left is the gate start (`1e15ccd`), right is this gate. The scripted battle is real time, and this container renders
at about 2 fps, so the two runs reach different moments and results. The simulator is unchanged: the bridge determinism tests pass.

## 2. Instrumentation [M]

**F3 overlay** (`scripts/perf.gd`; `-- perf=1` starts it on). It shows:
* frames per second, frame-time p50, p95 and max over the last 240 frames, with a graph;
* spikes over 33 ms and the worst spike;
* render CPU and GPU time from the viewport timers;
* draw calls, primitives and objects;
* GDScript time per subsystem: troops, interpolated states, UI, camera, order marks, bridge I/O;
* visible, animated and shadow-casting men;
* static and video memory;
* the bridge: snapshots/s, KB/s, bytes per message, parse time, round trip (ping every second), render delay, command → visible
  effect;
* the Node process's own report, from the new protocol message `perf`, sent once per second: CPU %, simulator tick time (average
  and max), JSON time, bytes, RSS.

**Logging:**
* `-- perflog=file.csv` writes one line per second.
* `-- perfrun=DIR label=NAME q=low|medium|high [abl=…]` plays a reproducible scripted battle and measures four fixed segments: the
  approach at 118 m, then melee at 24, 75 and 170 m. It writes `DIR/perf-NAME.json`.
* **Ablations** (`abl=`): `shadows`, `troop_shadows`, `grass`, `veg`, `anim`, `anim_full`, `troops`, `ground`, `post`, `ui`.
  `abl=legacy` restores the gate's starting point: every man posed every frame and every man casting a shadow.

**Graphics presets** (`scripts/quality.gd`): low, medium and high. Switch with F2 at runtime or `-- q=`.

| Knob | Low | Medium | High |
|---|---|---|---|
| Shadow atlas | 1024 | 2048 | 4096 |
| Shadow splits | 1 | 2 | 4 |
| Troop shadows | none | ≤ 70 m | ≤ 160 m |
| Grass | off | 80 m | 115 m |
| Vegetation LOD switch (`lod_near`) | 35 m | 60 m | 95 m |
| Vegetation cull scale | ×0.7 | ×1.0 | ×1.25 |
| MSAA | off | 2× | 4× |
| Glow | off | on | on |
| Animation LOD: full / ⅓ / ⅙ rate up to | 35 / 90 / 160 m | 60 / 130 / 220 m | 110 / 220 / 400 m |

## 3. Diagnosis and performance changes [M]

**The Node bridge is not the bottleneck** (headless, scripted battle at ×1):
* **Traffic:** 10 snapshots/s, 540–615 bytes per message, 6.5–7.3 KB/s.
* **Client parsing:** 0.3–0.4 ms per second in total.
* **Node process:** 0.6–1.4 % CPU, about 54 MB RSS.
* **Simulator tick:** 0.19–0.33 ms on average, at most 1.25 ms.
* **Server JSON:** about 0.2 ms per second.
* **Round trip, including one client frame:** 6–9 ms.

**The client polls the pipe once per frame.** Latency therefore follows the client's frame time. In the software-rendered runs
(about 2 fps), the round trip measured 0.5–1.1 s for that reason alone. On hardware at 60 fps it is one frame plus about 1 ms [A].
Changing that would mean dispatching messages from the reader thread; it is not needed at 60 fps.

**GDScript per frame**, headless. Legacy = this gate's code with LOD off (`abl=legacy`); the gate-start UI cost is shown separately.

| Segment | Troops: legacy → now | UI: gate start → new HUD before fix → now | Total: legacy → now | Animated men: legacy → now | Shadow-casting men: legacy → now |
|---|---|---|---|---|---|
| Approach, 118 m | 1.24 → 0.79 ms | 0.05 → 0.33 → 0.06 ms | 1.65 → 0.93 ms | 41 → 10 | 41 → 0 |
| Melee, 170 m | 1.33 → 0.72 ms | 0.06 → 0.32 → 0.06 ms | 1.73 → 0.84 ms | 49 → 8 | 49 → 0 |
| Melee, 75 m | 1.70 → 1.16 ms | 0.07 → 0.31 → 0.06 ms | 2.09 → 1.30 ms | 51 → 16 | 51 → 0 |
| Melee, 24 m | 1.62 → 1.42 ms | 0.05 → 0.34 → 0.09 ms | 2.06 → 1.58 ms | 47 → 39 | 47 → 35 |

**Render load**, software GL at 1280 × 720, medium. Draw calls and primitives are hardware-independent:

| Segment | Legacy LOD | This gate | Low | High |
|---|---|---|---|---|
| Approach | 201 calls · 469k primitives | 165 · 342k | 157 · 337k | 224 · 557k |
| Melee, 170 m | 242 · 533k | 206 · 403k | 182 · 394k | 211 · 400k |
| Melee, 75 m | 196 · 511k | 151 · 352k | 142 · 319k | 232 · 673k |
| Melee, 24 m | 132 · 369k | 121 · 331k | 94 · 252k | 156 · 437k |

The new labels and footprints add about 20–40 draw calls (`perf-final-gl-medium.json`). These software runs used intermediate code
during development, so compare their call and primitive counts only.

**Changes:**
* **Animation LOD.** Animation players are advanced manually: every frame near the camera, every 3rd or 6th frame further out (with
  the accumulated time), frozen beyond the far distance. Deaths play out, then stop.
* **Troop shadows** are cast only within the preset's distance.
* **Interpolated states** are computed once per frame instead of 3–4 times.
* **UI** text and styles are set only when they change.
* **Shader pre-warm.** The troop shader variants are compiled while the field loads, instead of at the first Roman sighting.
* **Smooth presentation clock** (§4).
* **Presets** (§2).

**What caused the Windows frame-rate instability is not proven.** This environment has no GPU and no Windows. The likely
contributors, all addressed above:
* hard snapping of the presentation clock between snapshots, which reads as stutter even at a steady frame rate;
* a shader compile on the first Roman sighting;
* full per-man animation and shadows;
* the cost of shadows, MSAA and vegetation on the GPU at 1080p, now adjustable with the presets.

The GPU share needs `run-perf.bat` (§8).

## 4. Control responsiveness [M]

* **Immediate acknowledgement.** Every order draws on the ground the same frame it is given: a ribbon from the band to its
  destination (or to the attacked band) and an end mark.
  * **Pending:** pale and dashed, until the simulator answers.
  * **Accepted:** solid, gold for movement and red for an attack. It follows the bands and fades after about 2.5 s.
  * **Refused:** a red ✕, plus the reason in the feed.

  The simulator stays the authority: the mark shows what was asked, not where the band will end up.
* **Command → visible effect:** from sending the order to the first snapshot showing it, 3–8 ms headless (`cmd_effect_ms`).
* **Pause and resume** show at once. The client stops its presentation clock locally, the simulator confirms, and in-flight
  snapshots cannot flip it back for 300 ms.
* **Interpolation:** the presentation clock advances at the simulation rate and is steered gently towards one snapshot interval
  behind the newest snapshot. It never extrapolates. It resets only when it is more than about 3 intervals off.
  * The old clamp to [latest − 2, latest] produced visible jumps.
  * Render delay at ×1: about 85–140 ms, set by the 10 Hz simulation.

## 5. Soldier presentation (view only; combat and navigation rules unchanged) [M]

* **Formation identity in melee.**
  * Romans keep a close-order block (1.25 m files) whose front rank stops at the contact line.
  * Lusitanians spread into a loose, staggered line (1.75 m) that presses and pulls back.
  * Front ranks stand about 1.3 m apart; rear ranks wait in guard (shield guard for Romans).
  * No man stands closer than 1 m to an enemy man.
* **Contact actions.** Front-rank men alternate attacks, parries (`Sword_Block`) and guard on short individual timers, facing the
  nearest enemy man.
* **Casualties.** The simulator decides who and when. The man closest to the enemy falls (`Death01`), the man from the last slot
  steps forward into the gap, and a neighbour flinches (`Hit_Chest`/`Hit_Head`).
* **Walk ↔ jog ↔ sprint** keep the stride phase (same foot forward) and blend over 0.35 s. Animation rate still follows ground speed,
  against foot sliding.

**Not done [X]:**
* paired animations (both fighters synchronised);
* weapon-to-body contact;
* bespoke Lusitanian and Roman animation sets;
* turning on the spot and root motion.

The UAL clips are generic. Convincing close combat at 24 m needs authored animation, which is art cost, not engine work [A].

## 6. Tactical readability [M]

* **Side colour without big markers.** The soldier shader (`shaders/troop.gdshader`) adds a fresnel rim in the side colour (cream for
  Lusitanians, red for Romans) and a slight value lift. Both grow with camera distance, so men stay distinct from the ochre ground at
  tactical zoom and look normal close up.
* **Footprints.** From about 45 m, a small disc in the side colour under each standing man. A band reads as a coloured patch with its
  real frontage and depth: a column, a block or a loose line. Selected bands get gold discs at every distance.
* **Labels.** Name plus one pip per man, hollow for the fallen; dimmed while hidden; red outline while fighting.
  * Shown from about 40 m, at a constant 14–16 px size.
  * Decluttered in screen space in priority order (selected, own, engaged): each overlapping label is lifted one line. After three
    lines it is hidden; its band is still marked by its footprints.

## 7. Interface [M]

* **Status strip** (top centre): O VAU, phase, battle clock, signal state, speed.
* **Event feed** (top right): last five events.
* **Band cards** (bottom left): name, pips and state (hidden, ready, fighting, routed, gone), with a gold border when selected.
* **Controls:** F1 opens the full list.
* **Result and error panels:** titled.

**Removed:** seed and FPS from the HUD, the full-width help line.

**Not done [X]:**
* pt-PT texts (still the game's EN catalogue);
* icons;
* minimap;
* the preparation, deployment and objectives screens, which are out of scope here.

## 8. Builds and reproducible measurements

**Packages** (sent with this gate, not in the repository): `tools/package-live.mjs` adds the Godot executable, `sim/` (Node v24.22.3,
SHA-256 checked, the bridge and 13 simulator modules) and launchers. The Linux package passed with no Node on `PATH`:
* the end-to-end check `-- autotest=1`: 7/7 [M];
* the performance run [M].

The Windows package was built and **not run** [X].

**On the target PC (Windows):**
1. Close other apps, plug in power, 1920 × 1080.
2. Run `run-perf.bat`. It runs the scripted battle once per preset (low, medium, high), about 2 minutes each, and writes
   `benchmark\perf-low.json`, `perf-medium.json` and `perf-high.json`. Each file holds, per segment:
   * frame-time mean, p50, p95, p99 and max, and fps;
   * render CPU and GPU time;
   * draw calls and primitives;
   * GDScript per subsystem;
   * animated and shadow-casting men;
   * bridge traffic, round trip and command → effect;
   * the Node report.
3. Optional: play with `F3` on, or start `sentinel-godot-vau-live.exe -- perf=1 perflog=perf.csv` and send the CSV.
4. Note the GPU, driver, CPU, RAM and power mode.

`run-benchmark.bat` (the engine comparison with Three.js, `vau-live.md` §6) is unchanged.

**Pass criteria proposed for the gate [A]:** medium at 1080p on the reference desktop GPU with p95 ≤ 16.7 ms and no spikes over 33 ms
in any segment. Low at the same on integrated graphics.

## 9. Tests [M]

* `node --test experiments/godot-vau/bridge/test/bridge.test.mjs`: 9/9. This includes a new test of the `perf` message and of
  `pong` echoing the request id.
* Godot `-- autotest=1`: 7/7 from source and from the packaged Linux build, with 0 fog-of-war leaks.
* The bridge determinism tests are unchanged and pass, so the simulator's results are untouched.

## 10. Commercial readiness assessment

Target: a Steam desktop game with handcrafted maps, preparation budgets, abstract battlefield objects, reconnaissance and persistent
campaign consequences.

**Supports adoption:**
* **Terrain, lighting and atmosphere** are clearly ahead of the Three.js build (playtest).
* **Godot's scene and tool workflow fits handcrafted maps** [A]: authored scenes, editor-placed objects, custom inspector tools for
  preparation objects.
* **Desktop export** works from the command line [M].
* **The art pack imports natively** (logistics pack, `vau-live.md` §4) [M].
* **The bridge** keeps the proven simulator authoritative at negligible cost (§3) [M].
* **Performance headroom on the CPU side is large:** about 1–1.6 ms of GDScript per frame for 101 men [M].

**Risks and open questions:**
1. **Renderer.**
   * Everything here uses the Compatibility (OpenGL 3.3) renderer, because this environment has no Vulkan.
   * A commercial desktop release should be evaluated on **Forward+** (Vulkan and D3D12): better shadows, GPU culling, and
     compute-based effects for crowds and fog of war. Not tested [X].
   * This is the most important remaining technical check.
2. **Crowds.**
   * One skinned `Skeleton3D` per man is fine at about 100 men.
   * Larger battles would need GPU-animated instancing (vertex-animation textures in a MultiMesh) [A]. That is a known, solvable
     pattern, but real work.
3. **Animation quality.** Believable melee needs authored animation: paired strikes, shield work, Lusitanian and Roman movement sets.
   That is an art budget item whichever engine is used.
4. **Two stacks.** Shipping Node inside a Godot game works (packaged runs [M]). It adds about 90 MB, process management and a
   second language. The protocol keeps a later port of the simulator to C# or GDScript possible without touching the client [A].
5. **Steam integration** (achievements, cloud saves, Deck) would use a GDExtension such as GodotSteam. Not evaluated here [X].

## 11. Recommendation

**Adopt Godot as the presentation client for the tactical battles, conditionally, on the gradual path.** Godot is the presentation;
the JavaScript simulator stays authoritative over the bridge (`vau-live.md` §7: 10–16 weeks to Steam-desktop parity for the tactical
battle). Do not start a full migration or move the campaign now.

**Conditions that close the gate:**
1. **Hardware runs.** `run-perf.bat` results on the reference desktop, and on an integrated GPU if relevant, meet the §8 criteria on
   medium and low respectively.
2. **Hands-on playtest** of this build confirms:
   * the command feedback feels immediate;
   * pause and movement no longer stutter;
   * troops and band identity read at tactical zoom without rings.
3. **A short Forward+ trial** of the same scene before committing art production to a renderer [A]: about 1 week.

**If condition 1 fails on medium** even after the presets, treat it as a GPU-side problem (shadows, vegetation, MSAA) to profile with
the F3 timers and RenderDoc before reconsidering the engine. The CPU, bridge and simulator costs measured here leave ample margin.

**Remaining limitations:**
* No GPU or Windows measurement here.
* No Forward+ test.
* Melee is still built from generic clips.
* UI only in English.
* No preparation or deployment UI (out of scope).

## 12. Hardware review (i7-6700, GTX 1060 6 GB, 1920 × 1061) and benchmark corrections

**Reported:**

| Preset | Average FPS | Worst p95 | Max |
|---|---|---|---|
| Low | 56.3 | 22.39 ms | 246.17 ms |
| Medium | 53.3 | 23.39 ms | 30.03 ms |
| High | 53.5 | 21.27 ms | 27.49 ms |

The three JSON files and the recording **were not received in this environment**, so items marked [A] could not be checked against
them.

**Flaws found in the benchmark I shipped in §8, all fixed [M]:**

1. **vsync was on during `perfrun`.**
   * The engine comparison (`bench=1`) disabled it; the live-battle run did not.
   * On a 60 Hz screen this caps capacity. Average FPS that is almost identical across presets (53–56) while the presets change MSAA,
     shadows and grass is the signature of a frame-rate cap, not of a GPU limit [A].
   * Now vsync is off by default (capacity). One extra run with `vsync=1` measures what a player sees.
   * The window also ran at 1920 × 1061 (title bar); the benchmark now runs fullscreen at 1920 × 1080.
2. **Battle states were not equivalent between runs.**
   * Commands were issued from the frame loop, and the battle ran in real time while the client waited for events.
   * My own runs started the "melee" segments at t = 23 s, 30.8 s and 92.6 s.
   * Now every segment starts from a fresh simulator process. It replays a fixed command plan with `step` (paused) up to a fixed tick:
     40 for the approach, and 20 ticks after the first tick with two bands engaged for the melee segments, which is tick 330 on this
     branch.
   * It records the authoritative state hash and settles the camera while still paused, then measures at ×1.
   * Verified: identical hashes and start ticks across presets, renderers and runs (`hardware-review/perf-*.json`). The screenshots of
     the start state are pixel-for-pixel the same battle (`medium-vs-low-*.jpg`).
   * Each segment reports `sim.tick_start`, `tick_end` and `ticks_per_s`.
3. **The RTT statistics were wrong.**
   * `rtt_ms` was the last sample.
   * `rtt_max_ms` was halved every second, so it could fall below the "mean".
   * Now there are two series of all samples in the segment, each with n, mean, p50, p95 and max:
     * `rtt_pipe_ms`: send → reply read by the reader thread. Measured 0.2–0.6 ms.
     * `rtt_frame_ms`: send → reply handled on the main thread, which includes the wait for the next frame.
4. **41 ticks/s and 36.56 snapshots/s in the Medium approach.** That is exactly the signature of the simulation running at ×4: the
   server's 16 ms loop sends one snapshot per batch, so at ×4 about 40 batches a second carry 1–2 ticks each. The old script only
   asked for ×1 and ×8. Key 3 sets ×4, and `perfrun` still accepted keyboard input. The likely cause is therefore a key press during
   the run [A]. Input is now ignored during `perfrun`, and `ticks_per_s` is recorded per segment.
5. **The 246 ms spike in Low.** Low was the first of the three runs, so the driver's shader cache was cold. The old script's first
   order drew the ground mark, whose material was not pre-warmed, inside the measured approach segment. Medium and High, which ran
   later, peak at 27–30 ms. Most likely a first-use shader compile [A].
   * The order-mark and ping materials are now pre-warmed during loading.
   * Every run first plays all segments for 3 s unrecorded. That pass is kept as `first_pass`, so cold-cache hitches stay visible but
     separate.
   * Every segment lists its five worst spikes with time, tick and visible men.

**Far views [M, software renderer: per-pixel costs are exaggerated, call and primitive counts are not].** Ablations at 170 m and 240 m
(`hardware-review/perf-far-*.json`), frame time as a share of the full scene:

| Ablation | 170 m | 240 m | Also |
|---|---|---|---|
| Ground shader replaced by a flat material | 51 % | 42 % | — |
| No vegetation | 89 % | 88 % | −90 to −110 draw calls, −95k to −150k primitives |
| No shadows | 88 % | 84 % | — |
| No troops | — | — | −180k primitives: full-resolution skinned men even at 240 m |
| No grass, no post-processing | about 100 % | about 100 % | — |

The ground shader samples 28 textures per pixel: 4 layers × 2 tilings, plus 4 normal maps × 2 tilings. On a GTX 1060 that is a few
tenths of a millisecond at 1080p [A], so it is not expected to limit that card. It matters for integrated graphics.

**Change made:** the **Low** preset now uses a variant of the same shader source (`#define GROUND_LITE`: one tiling, no normal maps,
8 samples). Medium and High are unchanged. Software frame time at the far views with Low: 160 ms against 581 ms with Medium (this
comparison also includes MSAA, which Low turns off). Visual comparison at the same battle tick: at 240 m Low is practically
indistinguishable from Medium; at 75 m it loses the grass and some ground relief.

**Not done, to decide with the hardware numbers:**
* a reduced-poly troop LOD or impostors beyond about 150 m (−180k primitives);
* larger vegetation tiles (fewer draw calls).

**Forward+ trial [M here, timing needs the GTX 1060].** The same project and shaders run on Forward+ (Vulkan; Mesa lavapipe here)
with no code change, and reach the same state hash as Compatibility. The look differs (`compat-vs-forwardplus-lavapipe.jpg`): darker
ground and brighter foliage, from the linear HDR pipeline (vertex colours, glow, tonemapping). If Forward+ is adopted, that needs a
calibration pass of about 1–2 days [A]. The package has a Forward+ play launcher and three Forward+ benchmark runs.

**New package** (`sentinel-godot-battle-review-win64.zip`, simulator from this branch):
* `JOGAR - Play the battle.bat`: manual play.
* `JOGAR - Play (Forward+ renderer).bat`: the same, on Forward+.
* `BENCHMARK - Desempenho (12 min).bat`: 7 runs of the same deterministic battle, fullscreen 1920 × 1080:
  * Compatibility low, medium and high, with vsync off;
  * Compatibility medium with vsync on;
  * Forward+ low, medium and high.

  Each run measures five segments: approach at 118 m, melee at 24, 75 and 170 m, overview at 240 m. Results go to `benchmark\perf-*.json`.

**Decision rule [A]:**
* **Adopt Godot for the battles** if Compatibility or Forward+ **medium** with vsync off reaches **p95 ≤ 16.7 ms** in every segment,
  and the vsync-on run shows no spikes over 33 ms after the first pass.
* **Choose the renderer** by those numbers and by the look.
* **If neither renderer meets it on the GTX 1060:** the remaining levers are the troop LOD and fewer vegetation draw calls, both
  bounded work. They do not reopen the engine question unless the GPU timers show a cost Godot cannot reduce.
