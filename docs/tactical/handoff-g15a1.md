# Handoff — G1 / Stage 0 / G1.5a / G1.5a.1 (for Codex and OpenCode)

Branch `feature/guerrilla-g1`. Playable build: `tactical-proto.html?map=vau&seed=N&q=baixa|media|alta` (serve the repo root). The M1.2 patrol (`tactical-proto.html` with no `?map`), the campaign and the legacy chapters are unchanged. Not started: G1.5b, G2, campaign integration.

## Simulation entry points (`src/tactical/sim.js`)
`createBattle({ seed, groups, exits, coverAt, los, maxTime, cargo, terrain })`, `command(battle, side, cmd)`, `step(battle)`, `run(battle, seconds)`, `reveal`, `alert`, `outcomeOf`, `summary`, `groupOf`. Fixed step `DT = 0.1`, seeded RNG only. Orders: `atacar | manter | retirar | mover` (+ `tomar | queimar` with `cargo`). Every new hook is optional and a no-op without `terrain`: the M1.2 and G1 fingerprints (`tests/tactical-cargo.test.mjs`, `BEFORE_G1`) are unchanged, and `AFTER_G15` pins Vau sessions. Do not change update order or RNG draws without updating those hashes deliberately.
Session wrapper: `proto/session-vau.js` `createVauSession({ seed, placement, field })` (`order`, `signal`, `tick`, `visibleIds`, `progress`, `report`); `proto/session.js` is the M1.2 equivalent and is what the campaign bridge uses.

## Terrain and route interfaces
- `src/tactical/terrain.js`: `bakeMap(def)` bakes one grid of heights and 12 terrain kinds (`KINDS`: cover, conceal, speed, passable, rough) with exact IEEE arithmetic only (no `Math.sin/exp/pow/hypot` etc. in baking; enforced by a test). Map methods: `heightAt`, `slopeAt`, `kindNameAt`, `coverAt`, `los`, `def`. No Three.js in this module.
- `src/tactical/maps/vau.js`: `vauDef`, `makeVau('240' | '160')` (240 × 180 m is the reference scale). `maps/vau-field.js` `vauField()` returns the field used by the sim and the view: `map`, `nav`, `roadAt`, `roadAhead(x)`, `canPlace`, `nearestPlaceable`, `coverSpot`, `startsHidden`, `defaultBand`, `column(seed)`, `mistOf(variant)`, `concealAt`, `los`, `EXITS`, `ford`, `fordAlong`.
- `src/tactical/nav.js` `makeNav(map)`: deterministic A* (integer costs, fixed neighbour order and tie-breaks): `findPath`, `move`, `passable`, `speedAt`, `clearAt(x, y)` (metres to the nearest obstacle), `polyCost`. Routes are polylines in `order.path`.

## Formation movement and occupancy
- Simulation (authoritative): a group is a circle of radius `radius(men)` (`combat.js`). `nav.move` blocks obstacles and same-side overlap (candidate rotations ±30/60/75°), slows in narrow gaps (`squeezeMin`), repaths after 4 s stuck and then allows pass-through. Occupancy = group circles only; individual men have no sim state.
- View only (`proto/view-vau.js`): slots per man (`slots`), smoothed formation facing `v.face`, squeeze `v.sq` from `clearAt` (centre and 5 m ahead), per-man gait with hysteresis (`gaitOf`), animation rate matched to real speed (`troops.js` `setRate`), terrain tilt and smoothed height. None of it feeds back into the sim. Test hooks: `view.gaitStats()`, `view.squeezeOf(id)`, `view.formationWidth(id)`.

## Roman reaction controller
`proto/roman-vau.js` `createRomanVau(field, seed)`: `update(battle)` after every step; returns events (`avistado`, `descoberto`, `corneta`, `alerta`, `apoio`, `investiga`, `segura`, `foge`); `intentOf(id)`, `temperOf(id)`. Tunables in `BRAIN` and `data.js` `HORN` (range 150 m, delay grows with distance). Scouts go first, a spotter sounds the horn, listeners alert after a delay, aggressive groups investigate and cautious ones hold. It only issues normal `command(battle, 'romanos', …)` orders and only sees what `vision.js` lets Rome see. It is local and simple, not the G2 AI.

## Visibility rules
`src/tactical/vision.js`: `sightRange(env, observer, target)` (`VISION`: 90 m, scouts ×1.35, target concealment from terrain, mist variant, 7 m floor), `sees` (range + line of sight over relief), `stepVision` (every 2nd step, 1.5 s grace), `visibleFor(battle, side)`. `foesOf`/`parseOrder` are vision-gated (attacking an unseen group is refused). The renderer only receives groups the band sees (`main.js` `shownGroups`), including rings, labels, sounds and events; camera, zoom and tilt reveal nothing (`tools/e2e-tactical-camera.mjs`, `e2e-tactical-vau.mjs`). Band silhouettes use depth test only for the player's side.

## Selection and command APIs (`proto/main.js`, Vau only)
`ui.selected` is the primary id and `ui.also` the rest (cleared lazily when `ui.selected` changes elsewhere). `selectedIds()`, `toggleSelect(id)`, `setSelection(ids, primary)`, `selectInBox(x0, y0, x1, y1)`. Shift+click (group or card) toggles; Shift+drag draws a box. `order(cmd | (group, id, ids) => cmd | null)` sends one order per selected group. `spreadTargets(ids, p)` keeps each group's offset from the selection centroid (capped at 30 m), snaps to passable ground and separates targets. Right-click: move (hidden groups sneak, others march), attack a visible foe, Shift+right-click fall back; H, B and attack apply to all selected. Debug: `window.__proto` (`ui`, `view`, `field`, `order(id, cmd)`, `selectedIds`, `run(seconds)`, `visible()`). Camera: `proto/camera-rig.js` (pure, tested) and `view.zoomAt/grabStart/grabMove/grabEnd/cameraKeys/cameraUpdate/rig`.

## Limitations relevant to convoy integration
- The Vau has no convoy: the G1 cargo rules (`src/tactical/cargo.js`, `createBattle({ cargo })`) exist and work in the M1.2 map (`?op=comboio`) but carts have not been ported to the Vau (cart paths, towing speed on the grid, escort reaction, burn/take orders on `nav`).
- Roman reaction is local: no reinforcements, retreat order, cavalry or formations; carts would need escorts and a horn/alert response in `roman-vau.js`.
- No battle objective or degrees of success on the Vau; the result is the M1.2 outcome set.
- A group that shows itself (leaves cover, attacks) never hides again.
- Multi-selection moves and stops together only; no formation editor or coordinated attack.
- Performance was measured with SwiftShader only (about 0.25–0.48 M triangles per view at medium, `tools/measure-vau-views.mjs`); integrated-GPU frame time is unverified (`?perf`, Shift+P, `?q=`).
- Fog-of-war is enforced in `main.js`/view; anything that adds new on-screen information about Roman groups must go through `shownGroups`.

## Verification
`npm test` (837), `npm run smoke`, `node tools/check-map-assets.mjs`, 23 scripts `tools/e2e-*.mjs` (new: `e2e-tactical-camera`, `-formation`, `-selection`). Before/after evidence: `production/qa/evidence/guerrilla-g15a1/` (`comparacao-*.jpg`, `*-tira-*.jpg`, generated by `tools/capture-vau-views.mjs` and `tools/contact-sheet.py`).
