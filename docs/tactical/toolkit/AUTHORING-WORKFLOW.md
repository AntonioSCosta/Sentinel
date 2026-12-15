# Authoring workflow: toolkit map → Godot 2D battle

The toolkit authors terrain in metres. The Godot project plays a 64 × 40 tile field. The exporter is the only bridge;
the Godot runtime owns rendering, navigation, combat and the HUD.

## 1. Start from a scenario spec

Templates live in `src/tactical/toolkit/templates/`. Dump one as editable JSON:

```sh
node tools/sentinel-map-tool.mjs spec mountain-pass-ambush --out work/mountain-pass.json
```

The file is a `sentinel.scenario/1` document. The fields that matter most:

| Field | Effect |
| --- | --- |
| `size`, `seed`, `cell`, `margin` | Field size in metres. The seed makes the composition repeatable. |
| `terrain.relief` | Base height, roughness and explicit hills (`x`, `y`, `r`, `height`). |
| `terrain.patches` | Rock, forest or other polygons painted with a ground kind. |
| `terrain.roads`, `terrain.paths` | Centrelines in metres. The road becomes the main ribbon; paths become trails. |
| `terrain.rivers`, `terrain.fords` | Water and crossings; the Godot renderer draws them when water tiles exist. |
| `terrain.forests`, `terrain.rocks`, `terrain.terraces`, `terrain.structures` | Density and scatter controls. |
| `objects` | Barricades, traps, concealment, extraction points, watchtowers, roundhouses and so on, with stable ids. |
| `routes` | Authored player routes. Validation checks that they are walkable. |
| `objectives` | Markers and labels. They are metadata in Godot, not victory rules. |
| `spawns`, `entrances`, `extractions` | Band spawns, Roman approach and exits. |
| `discoveries` | Exploration points with stable ids, `object_id`, `find` index and a short trace note. Metadata only. |
| `exploration` | Location block, Viriato spawn, camera focus, plaza and the direct-control handoff note. |
| `metadata` | Campaign-facing tags (encounter type, terrain, time of day, region). |

Ground kinds map to existing Godot tiles: `prado`→grass, `seco`/`clareira`→meadow, `urze`→heather,
`souto`/`sobreiral`→forest floor, `granito`→crag/cliff, `estrada`→road, `trilho`→goat trail, `socalco`→high grass,
`agua`→water, `vau`→ford.

## 2. Validate before exporting

```sh
node tools/sentinel-map-tool.mjs validate mountain-pass-ambush
node tools/sentinel-map-tool.mjs validate --in work/oxthraca-ruins.spec.json
```

Fix errors (unreachable objectives or discoveries, blocked entrances, overlapping structures, impossible slopes).
Warnings are usually about tight routes or missing crossings. The exporter also proves the tile result by compiling the
map and checking that preparation anchors, discoveries and exits are on walkable ground.

## 3. Export the Godot scenario

```sh
node tools/sentinel-map-tool.mjs godot2d --in work/mountain-pass.json
```

Default output: `experiments/godot-sentinel-2d/data/scenarios/<id>.json`. Use `--out <dir>` to write elsewhere.
The export contains:

- `grid` (64 × 40): `kinds`, `elev`, `cost`, `cover`.
- `props` using only existing Vau art ids, with clearings around spawns, anchors, objectives and exits.
- `road.waypoints` and authored `trails`.
- `exits` with pixel rects; `prep_anchors` with planner kinds, costs, radii and effects.
- `objectives`, `spawns`, `roman_column` and `battle` settings.
- `discoveries` and `exploration` when the spec declares them. An exploration export has no Roman column, no
  preparation anchors and `battle.type = "exploration"`.
- `mapping`: scale, conversions, snapped objectives and unsupported interactions.

## 4. Preview and test

```powershell
godot --path experiments/godot-sentinel-2d --resolution 1600x900 `
  res://scenes/mountain_pass_playtest.tscn -- --scenario=res://data/scenarios/mountain-pass-ambush.json

godot --path experiments/godot-sentinel-2d --resolution 1280x720 `
  res://scenes/oxthraca_exploration.tscn

godot --path experiments/godot-sentinel-2d --resolution 1280x720 `
  res://scenes/oxthraca_preview.tscn
```

The Oxthraca playable scene is a local location visit over the same export: direct control of Viriato, persistent
discoveries, three exits and a canonical campaign result. The preview remains camera-only for a clean overview. The
toolkit still exports data and art ids; it does not own a controller. Headless checks:

```powershell
godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_scenario_import.gd
godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_playtest_flow.gd
godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_oxthraca_scenario.gd
godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_oxthraca_exploration.gd
node --test tests/tactical-toolkit.test.mjs
```

The JS suite includes a stale-export check: if the committed JSON no longer matches the template, the test fails
until `godot2d` is run again.

## 5. Keep three layers separate

| Layer | Owner | Where | Rule |
| --- | --- | --- | --- |
| Visual assets and final art direction | Astra | `assets/vau/`, sprites, future environment art | The exporter names existing prop ids; it does not create art. |
| Tactical properties | Toolkit + Godot runtime | `grid.cost`, `grid.cover`, `grid.elev`, anchors, exits | Values must come from authored terrain, not special cases in the exporter. |
| Campaign consequences | Campaign system (not in this branch) | `metadata`, future encounter contract | The tactical export must not decide rewards, saves or progression. |

## 6. Scale and balance

The Godot field is 64 × 40 tiles at 16 px; Mountain Pass is 220 × 160 m, so one tile is about 3.44 × 4.00 m.
Authored distances, radii and timings in metres do not carry over unchanged. Retune:

- preparation radii and the preparation zone,
- squad movement and Roman march timing,
- anchor effects (stall seconds, speed factors) for the tile scale,
- the 240 s time limit.

## 7. Adding a new scenario

1. Copy a template file or dump a spec and change `id`, `size`, terrain, objects, routes, spawns and extractions.
2. Give every object a stable id: `<scenario>.<kind>.<name>`.
3. For an exploration place, add `discoveries` and `exploration`; give each discovery a stable id and a `find` index.
4. Validate and export.
5. Point a playtest scene copy (or `--scenario=`) at the new JSON and check reachability and anchors. For an
   exploration place, use `LocationScene2D` with a new scene, title and persistence paths; keep movement, camera and
   discovery logic out of the exporter and the toolkit.
6. Commit the spec (if authored as JSON) and the export together. Keep `art/troops/` and other unrelated files out.
