# Tactical terrain & scenario toolkit v2

Authoring tools for tactical maps that read as natural terrain, not rectangles. The toolkit builds a map definition for
the existing tactical stack (`src/tactical/terrain.js`, `nav.js`), adds reusable scenario objects and four experimental
layouts, and validates them before anyone plays them.

Branches: `tools/sentinel-tactical-terrain-v2` holds the toolkit; `compat/tactical-toolkit-godot-2d` carries it onto the
active Godot 2D project. The campaign engine and the 3D project are untouched.

Repository access (corrected): all five expected branches exist on `origin`. The earlier note that they were absent was
wrong: the local clone had not fetched since those branches were pushed, while its fetch refspec was already the normal
wildcard. `git fetch origin --prune` brought in 126 remote refs. Godot 2D base: `feature/sentinel-world-expansion-v3`
`f1a5f00`. `experiment/sentinel-2d-hybrid-combat-v2` now points at `070cb95`, which descends from the `63185d2` named in
the brief. See `experiments/godot-sentinel-2d/docs/TOOLKIT-COMPATIBILITY.md` for the full diagnosis and compatibility
report.

The Godot 2D compatibility path uses this toolkit as an offline authoring pipeline (`godot2d` export + the loader in the
Godot project). The 3D viewer under `art/tactical-terrain-v2-demo/` is preserved but is not the target runtime.

## What is here

| Path | Purpose |
| --- | --- |
| `src/tactical/toolkit/terrain-composition.js` | Ridges, variable-width rivers with curved banks and fords, organic cliffs, mountain paths, forest density, rocky scatter, terraces and building pads |
| `src/tactical/toolkit/scenario-objects.js` | Object catalogue: bridges, gates, barricades, roundhouses, watchtowers, depots, enclosures, equipment, rocks, traps, concealment, extraction, campfires |
| `src/tactical/toolkit/scenario-format.js` | `sentinel.scenario/1` — normalise, compile to map + navigation, hash |
| `src/tactical/toolkit/scenario-validate.js` | P5 checks: reachability, entrances, overlaps, collisions, slopes, route quality |
| `src/tactical/toolkit/scenario-select.js` | P4 metadata matching. Pure: the campaign asks, this module answers |
| `src/tactical/toolkit/templates/` | The four experimental layouts |
| `src/tactical/toolkit/export.js` | JSON for the Godot demo and the art pass |
| `src/tactical/toolkit/godot2d-export.js` | `sentinel.godot2d.scenario/1`: 64×40 tile grid, props, trails, exits, preparation anchors for the active Godot 2D battle |
| `tools/sentinel-map-tool.mjs` | CLI: list, validate, select, export, godot2d |
| `art/tactical-terrain-v2-demo/` | Small Godot 4 viewer for the exported JSON |
| `tests/tactical-toolkit.test.mjs` | Composition determinism, layouts, object identity, every validation failure, selection, export |
| `docs/tactical/toolkit/scenario-format.md` | Field reference, object catalogue, validation codes |
| `docs/tactical/toolkit/AUTHORING-WORKFLOW.md` | Edit, validate, export, preview and test a map for the Godot 2D battle |

## Commands

From the repository root:

```sh
node tools/sentinel-map-tool.mjs list
node tools/sentinel-map-tool.mjs validate --all
node tools/sentinel-map-tool.mjs select --encounter ambush --terrain rocky
node tools/sentinel-map-tool.mjs export --cell 4
node tools/sentinel-map-tool.mjs spec mountain-pass-ambush --out work/mp.json
node tools/sentinel-map-tool.mjs godot2d --in work/mp.json
node --test tests/tactical-toolkit.test.mjs
```

`validate` exits with status 1 when a layout has an error. `export` writes `art/tactical-terrain-v2-demo/data/*.json`.
`spec` dumps an editable scenario document; `godot2d --in <file>` exports an edited one. `godot2d` writes
`experiments/godot-sentinel-2d/data/scenarios/mountain-pass-ambush.json` by default; pass an id or `--out <dir>` for
another layout.

## The four experimental layouts

| Layout | Geography | Routes | Main objects |
| --- | --- | --- | --- |
| `mountain-pass-ambush` | Two rock walls, a narrow neck, forested flanks | Pass road, goat path over the ridge, south scrub, through the wall gap | Barricades, traps, concealment, rock formations, lookout |
| `lusitanian-settlement-defence` | Spur above a river, roundhouses, gated road, terraces | South road, west path, east path, ford track | Gate, four roundhouses, watchtower, granary, barricades, traps |
| `roman-outpost` | Fortified spur, ravine, river ford, earthworks | West road to the gate, north ravine, ford road, oak flank | Gate, three watchtowers, depot, prisoner enclosure, earthworks |
| `abandoned-settlement` | River with a collapsed bridge, ruins, overgrowth | North road via upstream ford, riverside track, forest trail, downstream ford | Ruined roundhouses, collapsed bridge, lookout, old store, traps |

Each layout has at least three authored routes and several objectives. Terrain is provisional: the Astra environment
pass will replace the shapes and colours; the data format stays.

## Integration

### Play a layout in the tactical simulation

`compileScenario` returns the baked map and navigation that `createBattle` already accepts for maps with terrain. No
simulation change is needed.

```js
import { compileScenario } from './src/tactical/toolkit/scenario-format.js';
import { templateById } from './src/tactical/toolkit/templates/index.js';
import { createBattle } from './src/tactical/sim.js';

const { map, nav, spawns, extractions } = compileScenario(templateById('mountain-pass-ambush'));
const exits = { lusitanos: extractions.map(e => e.at), romanos: [/* your gates */] };
const battle = createBattle({
  seed: 147,
  groups: [
    ...spawns.map(({ at, height, ...s }) => ({ ...s, x: at.x, y: at.y, hidden: true })),
    // Roman groups and their orders are yours to build
  ],
  exits,
  coverAt: map.coverAt,
  los: map.los,
  terrain: { nav, concealAt: map.concealAt },
});
```

`map.coverAt`, `map.los`, `map.concealAt`, `nav.move` and `nav.findPath` are the same functions the Vau field uses
(`src/tactical/maps/vau-field.js`). Simulation order, random draws and fixed step are unchanged.

### Ask the campaign for a map (P4)

The campaign keeps its own encounter and state. It asks only for a local map id:

```js
import { selectScenario } from './src/tactical/toolkit/scenario-select.js';
import { SCENARIO_TEMPLATES } from './src/tactical/toolkit/templates/index.js';

const { selected } = selectScenario(SCENARIO_TEMPLATES, {
  encounterType: 'outpost-assault', region: 'lusitania-border', weather: 'fog', timeOfDay: 'night', objectives: ['rescue'],
});
// selected.id is the local map id; store it next to the existing encounter data.
```

Hard constraints are `encounterType`, `settlement` and required `objectives`; region, terrain, weather, time of day and
size only change the ranking. Ties break by id. Does not read or write campaign state.

### Objects

`compiled.objects` gives every instance its persistent id (`<scenario>.<kind>.<slug>`), footprint, cover, concealment,
sight range, state and interaction metadata (`action`, `label`, `durationTicks`, `requires`). Blocking objects already
become terrain obstacles during compilation.

Interaction handlers are owned elsewhere: Antigravity owns combat interactions, Claude Desktop owns campaign
consequences. This toolkit only describes what may be interacted with and for how long.

### Godot and art

`node tools/sentinel-map-tool.mjs export --cell 4` writes `sentinel.terrain-export/1` JSON: coarse height grid, ground
kinds, neutral palette, objects, routes, fords and metadata. Open `art/tactical-terrain-v2-demo/` in Godot 4.3+ and press
Play; keys 1–4 switch layouts. The demo uses flat placeholder meshes on purpose.

For the art pass, `terrainMeta.rivers[].banks` gives left and right bank lines, `terrainMeta.fords` gives crossing points
and `terrainMeta.rocks` gives scatter positions. These are authoring hints, not final art direction.

### Editor direction

There is no custom editor yet, and none should be built before the native options are measured. Godot's own 3D editor,
plus `GridMap` and the Terrain3D plugin, should be evaluated against this data format first. The format is deliberately
engine-neutral so either path can produce it. The small demo under `art/tactical-terrain-v2-demo/` is the reference
consumer, not an editor.

### Add or change a layout

1. Copy a template in `src/tactical/toolkit/templates/` and give it a new id and metadata.
2. Keep paths at least 3 m wide where they must carry groups; navigation works on a 2 m grid, so a 1.8 m path inside a
   cliff band will not be walkable.
3. Keep authored routes clear of blocking objects and outside the falloff of cliff walls; cross walls at the gaps.
4. Run `node tools/sentinel-map-tool.mjs validate <id>` until it is clean, then add the template to `templates/index.js`.
5. Export and look at it in the Godot demo before claiming the map reads well.

## Determinism and compatibility

- All composition is pure: no DOM, no Three.js, no wall-clock time. Terrain heights use only exact IEEE operations
  (`+ − × ÷`, `sqrt`, `floor`, `imul`), so browsers, Node and the export agree.
- `bakeMap` gained one optional field: `line.widthAt` for variable-width rivers. Without it, behaviour is byte-identical;
  the Vau terrain and session fingerprints still pass (`tests/tactical-terrain.test.mjs`, `tests/tactical-vau.test.mjs`).
- Scenario ids, object ids and seeds are stable; replays that use the same spec and seed produce the same grid and the
  same validation result.
- No campaign saves, encounter state or `viriato.campaign` data are touched.

## Limitations

- Terrain shapes are provisional blockouts; the Astra pass will replace the environment art.
- Objects are metadata plus neutral placeholder meshes; no visuals, animations or interaction handlers.
- The Godot demo was written against Godot 4.3 and has not been run on this machine (no Godot binary here).
- No editor UI: authoring is data plus the CLI. Investigate native Godot tools before building a custom editor.
- Validation reasons about the 2 m navigation grid and authored routes; it cannot prove a map is fun.
