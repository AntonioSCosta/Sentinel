# Godot interactive feasibility gate — «O Vau» live (branch `experiment/godot-vau-live`)

Isolated experiment, **not** a migration: production code, the campaign and the JavaScript simulator are untouched
(everything is under `experiments/godot-vau/`, `docs/godot/`, `production/qa/evidence/godot-vau-live/`). Base: `experiment/godot-vau`
(`9e73fa3`, itself on the approved G1.5a.1 checkpoint `268488e`). **[M]** measured here · **[A]** assumption/estimate · **[X]** not done.
No GPU exists in this cloud environment; every frame time here is software rendering and only the hardware runs in §7 will be meaningful.

## 1. Result

A complete interactive O Vau battle runs in Godot with the **existing JavaScript simulator as the authority** [M]:
start → hidden bands → sneak order → ambush signal → attacks → melee → battle end → result panel (outcome, losses, kills,
duration) → restart. Evidence: `production/qa/evidence/godot-vau-live/01…06-*.jpg` (scripted player input through the real bridge).
Automated end-to-end check (`-- autotest=1`, headless, through the real child process): 7/7 [M] — handshake 0.5 s, battle to result,
0 hidden Romans ever reached the client, orders acknowledged, restart replaces the process, a killed simulator is reported in < 10 ms,
clean shutdown leaves no process. The same check passes on the **packaged Linux build with its bundled Node** and no system Node on
`PATH` [M]. The Windows package was built but **not run** (no Windows here) [X].

## 2. Architecture

```
 Godot (presentation only)                              Node.js child process (authority)
 ┌──────────────────────────────────┐  stdin  NDJSON   ┌────────────────────────────────────────────┐
 │ live.gd: input → commands         │ ───────────────▶ │ bridge/server.mjs                           │
 │ BridgeClient: spawn, 2 reader     │                  │  createVauSession() from src/ (unchanged)   │
 │   threads, handshake, heartbeat,  │  stdout NDJSON   │  fixed DT clock × speed, pause, step        │
 │   crash detection, stop/kill      │ ◀─────────────── │  command log {tick, cmd} · fog-of-war filter│
 │ TroopsLayer: interpolates         │   snapshots,     │  events filtered like main.js onEvents      │
 │   snapshots (render_tick)         │   events, result │  report() → result; state hash for tests    │
 │ Landscape/Look: presentation      │                  └────────────────────────────────────────────┘
 └──────────────────────────────────┘
```

* **Why a Node subprocess** (vs embedding a JS engine or porting): it runs the *exact* production modules with no change, is
  deterministic by construction (same code, fixed ticks), needs no network, and is replaceable later (the protocol does not care what
  runs behind it). Embedding QuickJS/V8 as a GDExtension would avoid the extra process but means native builds per platform and a
  second JS runtime to validate [A]; porting means re-pinning every determinism hash [A].
* **Authority:** Godot never simulates combat, navigation, damage or visibility. It sends `order`, `signal`, `pause`, `resume`, `speed`.
* **Fog of war** is enforced in the bridge: hidden Roman groups are never serialised (positions, roster, events); the client cannot leak
  what it never receives [M, test].
* **Clock:** whole `DT = 0.1 s` ticks from real time × speed (0.25–64); the client renders `render_tick` interpolated between the last two
  snapshots (positions, facing), clamped so it never extrapolates [M].
* **Failures:** start failure, no handshake in 10 s, protocol mismatch (exit 2), unreadable line, 4 s of silence (heartbeat every 0.5 s
  while paused), process exit → overlay "The simulation stopped … F5 to restart". Closing Godot sends `quit`, waits 0.4 s, kills; the
  server also exits when its stdin closes [M].
* **Protocol:** `bridge/PROTOCOL.md` (v1, versioned, NDJSON). **Packaging:** `tools/package-live.mjs` adds `sim/` next to the executable:
  official Node v24.22.3 (SHA-256 checked against nodejs.org), the bridge and only the 13 simulator modules it imports (closure, no npm
  packages). Godot finds `sim/node[.exe]` beside itself, or uses `node` + the source tree in development.

## 3. Deterministic compatibility tests — `node --test experiments/godot-vau/bridge/test/` [M]

| Test | Result |
|---|---|
| Same plan through the subprocess twice → identical final state hash | pass |
| Bridge command log replayed **in-process without the bridge** → same hash (bridge adds no state) | pass |
| Real-time mode at ×40 with wall-clock jitter → the tick-stamped log reproduces the battle | pass |
| Fog of war: every snapshot's Roman groups == the simulator's visible set at that tick (80 snapshots) | pass, 0 leaks |
| Malformed JSON, unknown type, order before start → reported, server keeps running | pass |
| Protocol mismatch → refused, exit code 2 | pass |
| Client disappears (stdin closed) → server exits by itself < 2 s | pass |
| Attacking an enemy the band cannot see → refused by the simulator | pass |

All 8 also pass with `SENTINEL_SIM_ROOT` pointing at **PR #54** (`fix/vau-movement`, OpenCode, head `a8d14cd`), i.e. the bridge
runs other branches' simulators without copying code [M]. The Godot-side check is `-- autotest=1` (§1).

## 4. Integration compatibility (inspected 2026-11-30)

* `main` is still `f4b3dbe` (no Vau). The approved Vau checkpoint is `feature/guerrilla-g1` `268488e`.
* **PR #54 (OpenCode)** — open, targets `feature/guerrilla-g1`, changes `src/tactical/sim.js` (column exit, retreat completion). Not
  duplicated; compatible as shown above. When it merges, the bridge picks it up with no change.
* **G1.5b (Codex)** — `design/g1-5b-roman-supply-convoy` exists; no convoy gameplay here. Protocol impact when it lands [A]: snapshots
  need a `carts` array (position, owner, state, towing group) and the client needs `tomar`/`queimar` commands; the bridge already passes
  any `cmd` through `session.order`.
* **Logistics pack (FreeBuff, `art/roman-logistics`)** — evaluated from a temporary copy, nothing committed or changed [M]: the 8 GLBs are
  plain glTF 2.0 (no meshopt) and **import into Godot 4.7.2 unmodified in 6.6 s**; the ox is skinned (20 bones) with `Idle`/`Walk`
  playing natively (no retargeting needed); the cart carries named cargo meshes (amphorae, crate, rope, sacks) for modular load states;
  every piece has LOD0/LOD1 in the same file; the manifest's hitch points place the yoked team correctly
  (`production/qa/evidence/godot-vau-live/logistics-team-godot.jpg`). Licence CC0 (project-original, `art/LICENSES.md` on that branch).

## 5. The interactive client (limits)

Presentation variant of the Vau study, live. Controls: left click/Shift/box select, right click move (hidden bands sneak before the
signal) or attack a visible Roman, Shift+right click fall back to a point, right drag pan, middle drag rotate, wheel zoom to cursor,
Space signal, H hold, R leave the field, P pause, 1/2/3 speed ×1/×2/×4, Enter start, F5 restart.
Not implemented [X]: placement phase (default band placement), "fall back to the woods" (B), carts, sounds, ghost silhouettes,
formation squeeze, order paths drawn on the ground, pt-PT texts (names and results come from the game's EN catalogue via the bridge).

## 6. Benchmark builds and procedure (real hardware)

Both engines show the **same battle** (seed 1, scripted band policy), the **same five cameras** (`experiments/godot-vau/bench/shots.json`:
distante, intermedia, proxima at t = 58 s; melee, melee-longe at the busiest melee), **1920 × 1080**, **MSAA 4×**, **2048 shadow map**,
vegetation LOD distance 60 m (Three.js `media`), **vsync off**, HUD hidden. Compare **Godot `faithful`** with Three.js (same look);
`presentation` shows the cost of the improved look.

Godot (Windows package): close other apps, plug in power, then run `run-benchmark.bat` — it runs `faithful` then `presentation`
(`sentinel-godot-vau-live.exe --resolution 1920x1080 -- bench=1 shots=benchmark variant=…`, 120 warm-up + 600 measured frames per
camera) and writes `benchmark\godot-faithful-measure.json` / `godot-presentation-measure.json` next to the exe: average FPS, frame-time
p50/p95/p99/max, **GPU and CPU render time per frame** (Godot viewport timers), draw calls, primitives, static and video memory.
Linux: `./run-benchmark.sh` (same, plus process RSS).

Three.js: from a clone of the branch, `python -m http.server 8000` at the repo root, then start Chrome with
`chrome --window-size=1920,1080 --disable-gpu-vsync --disable-frame-rate-limit --enable-precise-memory-info http://localhost:8000/experiments/godot-vau/bench/three-bench.html?frames=600`
(or F11 on a 1080p screen; browser zoom 100 %). The page loads the unchanged production page into the same window, runs the same five cameras and downloads `three-bench.json`
(average FPS, p50/p95/p99/max, draw calls, triangles, JS heap, GPU name).

CPU/GPU utilisation and memory (not measurable from inside the page): Windows — PresentMon or CapFrameX for frame times and
GPU busy %, Task Manager → Performance (GPU 3D engine %, dedicated GPU memory) and Details (working set of the Godot process, or all
`chrome.exe` processes); Linux — MangoHud (`mangohud ./sentinel-godot-vau-live.x86_64 …`), `nvtop`/`radeontop`/`intel_gpu_top`, `top`.
Run each engine **3 times**, report the median, note GPU, driver, CPU, RAM, OS and power mode, and send back the JSON files.
Headless alternative for CI: `node experiments/godot-vau/bench/run-three-bench.mjs 600 three-bench.json`. Smoke runs here (software GL) only prove the tooling works: both benchmark modes completed and wrote their JSON files [M].

## 7. Cost estimate [A]

Judgement estimates in engineer-weeks for one developer with AI assistance, from the code involved: simulator 1 703 lines
(`src/tactical` + Vau session/brain), Three.js tactical view 1 375, tactical UI 1 809, campaign logic and maps 8 456,
legacy first/third-person game 5 469, i18n 1 647, tests 9 538. Art not included.

| Path | Scope | Estimate |
|---|---|---|
| **Gradual adoption** (Godot = presentation, JS = authority over the bridge) | harden bridge/protocol incl. carts & events (2–3); tactical client to parity: placement, all orders, sounds, silhouettes, HUD, i18n (4–6); content pipeline from the JS exporter to authored scenes, terrain/vegetation art pass (3–5); CI export, Node bundling, signing (1–2) | **10–16 weeks** for the tactical battle on Steam desktop |
| …then the campaign UI in Godot (logic stays in JS over the same bridge) | illustrated map, panels, menus | **+10–16 weeks** |
| **Full migration** (port simulator and campaign logic to C#/GDScript, all views) | simulator port + re-validation of every determinism hash (6–10); campaign logic (8–12); views/UI (14–22); test suite port (4–8); legacy chapters (8–14, or drop them) | **40–66 weeks** |

Main risk of gradual adoption: a two-stack product (Node runtime shipped inside a Godot game). Main risk of full migration:
determinism regressions and a long period without a playable build. Neither estimate is validated by a plan or by velocity data.

## 8. What the gate still needs

1. The hardware benchmark results (§6) on the target desktop and, if relevant, a Steam Deck.
2. Visual approval of the presentation look in the interactive build.
3. A decision on the architecture (bridge vs port), informed by §7.

## 9. Follow-up

The adoption gate (performance, responsiveness, soldier presentation, readability, UI, recommendation) is in `docs/godot/adoption-gate.md`.
