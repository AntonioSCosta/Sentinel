# Tactical toolkit → Godot 2D compatibility report

Branch: `compat/tactical-toolkit-godot-2d`, from `origin/feature/sentinel-world-expansion-v3` (`f1a5f00`).
Toolkit commits cherry-picked unchanged. No merge into `main`; the legacy 3D demo is preserved but not developed.

## 1. Repository access (P1)

```
$ git config --get-all remote.origin.fetch
+refs/heads/*:refs/remotes/origin/*

$ git ls-remote --heads origin   (selected)
integration/sentinel-2d-open-world-v03   f98276ff027c8473f5e995b528178b204973ecba
feature/sentinel-world-expansion-v3      f1a5f00517236d28ad9a8d6deec94f68f500d120
experiment/sentinel-2d-hybrid-combat-v2  070cb9512a69ebee75679ce66aec720059f672aa
art/sentinel-regional-world-map          418885950e4be8493bc8e54032bb09b9441deae9
art/vau-2d-interactive                   405edcdb25bdabc387b439efdbdf3e11de18f971
```

All expected branches exist on `AntonioSCosta/Sentinel`. Access was never blocked: fetch and HTTPS push work without
a prompt. The earlier "unavailable" state was a stale local clone — its fetch refspec was already the normal
wildcard, but no fetch had run since those branches were pushed. `git fetch origin --prune` added the missing objects
(126 remote refs now). `63185d2` from the brief is present on `experiment/sentinel-2d-hybrid-combat-v2`; that branch has
since advanced to `070cb95`.

Base choice: `feature/sentinel-world-expansion-v3` is the newest 2D line (80 × 52 campaign world, location contract) and
already contains the battle scene, navigation, preparation planner and the 64 × 40 Eagles' Road map.

## 2. Assessment (P2)

| Concern | Active Godot 2D | Toolkit export | Verdict |
| --- | --- | --- | --- |
| Terrain | `EaglesRoadMap` typed arrays: 64 × 40 `kind`, float `elev`, `cost`, `cover`; 16 tile kinds | Majority resampling of the metre grid, then roads and trails stamped; rock bands adapted to cliff tiles | Works |
| Elevation | Two tiers used by navigation and renderer (`CLIFF_TOP`, `HIGH_GRASS`) | Metres → tier 0/1/2 from the scenario's high contour | Works, coarse (two visual levels) |
| Navigation | `Nav2D` reads `cost` and `reach`; `_compute_reachability()` from road waypoint 2 | Cost table mirrors existing Eagles' Road values; loader recomputes reachability | Works |
| Collision | Movement blocking by cost 0 (water, crag, cliff face); no physics bodies | Impassable rock becomes `CRAG`/`CLIFF_FACE`; water remains water | Works for units |
| Object identifiers | Anchors with string `id`; exits with string `id` | Toolkit object ids are kept verbatim (`mountain-pass-ambush.barricade.north-barricade`, `mountain-pass-ambush.extraction.north-track`) | Works |
| Interactive objects | G4 planner: `obstruction`, `screen`, `withdrawalMark`; objectives have no runtime | Barricade/trap → obstruction, concealment → screen, extraction → withdrawalMark | Partial: watchtower, rock formations, campfire and abandoned equipment have no counterpart |
| Scenario selection | `ScenarioConfig2D` dictionary consumed by `BattleSim2D.start_new()` | `ScenarioSource2D` emits the same shape | Works programmatically; not added to the campaign menu |
| Astra art | `MapRenderer2D` draws existing prop ids (`tree_cork_oak`, `tree_pine`, `bush_heather`, `boulder_granite`, `roundhouse`) and cliff bands | Export uses only those ids, plus `jar` for abandoned equipment | Works, no new atlas needed |

A JavaScript offline exporter is acceptable here: it authors data, and the Godot runtime consumes the result. No
GDScript rewrite of the toolkit was done.

## 3. What was added (P3)

On `compat/tactical-toolkit-godot-2d` only:

| File | Role |
| --- | --- |
| `src/tactical/toolkit/godot2d-export.js` | `sentinel.godot2d.scenario/1` exporter: grid, props, road, exits, preparation anchors, presets, objectives, spawns, Roman column, battle settings |
| `tools/sentinel-map-tool.mjs` | New `godot2d` command (default: Mountain Pass Ambush) |
| `experiments/godot-sentinel-2d/data/scenarios/mountain-pass-ambush.json` | Committed export, 71 KB |
| `experiments/godot-sentinel-2d/scripts/world/scenario_map_loader.gd` | Applies an export to an existing `EaglesRoadMap`, recomputes reachability |
| `experiments/godot-sentinel-2d/scripts/sim/scenario_source_2d.gd` | Builds the `BattleSim2D` scenario dictionary |
| `experiments/godot-sentinel-2d/tools/test_scenario_import.gd` | Headless compatibility test (26 checks) |
| `experiments/godot-sentinel-2d/scripts/world/map_renderer.gd` | Small guard: draw the river only when the map has water |

### Mapping decisions

- Field: 220 × 160 m → 64 × 40 tiles, about 3.44 × 4.00 m per tile. Distances and timings tuned for the 220 m field
  do not carry over; the export keeps the geometry, not the pacing.
- Terrain: `prado`→`GRASS`, `seco`/`clareira`→`MEADOW`, `urze`→`HEATHER`, `souto`/`sobreiral`→`FOREST_FLOOR`,
  `granito`→`CRAG`, `estrada`→`ROAD`, `trilho`→`GOAT_TRAIL`, `socalco`→`HIGH_GRASS`, `agua`→`WATER`, `vau`→`FORD`.
- Rock: a vertical run of impassable rock with open ground to the south becomes `CLIFF_TOP`/`CLIFF_FACE`/`CLIFF_BASE`
  (two-row runs become face-only); other rock stays `CRAG` with boulder props. Result: 132 cliff faces and 44 crags.
- Props: 166, all existing art ids, placed deterministically from the export seed.
- Objectives: three, carried as metadata (`ambush-road`, `seal-east`, `watch-road`). A marker that lands on rock is
  snapped to the nearest open tile (`watch-road` moved; its original tile is recorded in `snapped_from`).
- Preparation: 8 anchors — 4 obstruction (2 barricades, 2 trap sites), 2 screen, 2 withdrawalMark. Three presets.
- Battle: 5 band groups, 4 Roman groups on the approach road, 2 extraction exits, `end_mode: "clear"` because this
  scenario has no carts for the default convoy-end rule.

Unsupported interactions, reported in the export's `mapping.unsupported`: watchtower, rock formations, campfire and
abandoned equipment have no Godot interactive counterpart. They remain terrain, props or briefing text.

## 4. Validation (P4)

Godot found and executed: `C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe`, version
`4.7.2.stable.official.ed1daf0bf`.

```
$ godot --headless --path experiments/godot-sentinel-2d --import
$ godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_scenario_import.gd
26 passed, 0 failed
```

Checks that passed: export loads; format; 64 × 40 grid; ground kinds; walkable road; cliffs and crags; elevation tiers;
road waypoints; 166 props; 2 exits; 8 anchors; all 3 objectives reachable; both exits reachable; planner selections stay
within the 5-point budget; 5 band groups; 4 Roman groups; anchors and objectives carried into the scenario dictionary;
`BattleSim2D` starts and runs 120 fixed steps with 48 units; `MapRenderer2D` builds 434 scenery nodes and 26 cliff bands.

Not validated:

- Visual quality and art direction: the test builds the renderer headlessly but takes no screenshot. Nobody has looked
  at the imported map on screen.
- Playability and balance: 120 simulated steps are a smoke check, not a session. The scenario is not reachable from the
  campaign menu; it is loaded programmatically.
- Objectives as victory conditions: metadata only, no runtime.
- Audio, UI, campaign progression, and the legacy 3D viewer.

## 5. Integration

```sh
node tools/sentinel-map-tool.mjs godot2d
node --test tests/tactical-toolkit.test.mjs        # includes the stale-export check
```

```gdscript
var data := ScenarioMapLoader.load_file("res://data/scenarios/mountain-pass-ambush.json")
var map := EaglesRoadMap.new()
var report := ScenarioMapLoader.apply(map, data)
if report["ok"]:
    var sim := BattleSim2D.new(map, Nav2D.new(map), G4Planner2D.new(map))
    sim.start_new(147, false, "", ScenarioSource2D.battle_scenario(data, map))
```

Housekeeping: on a fresh clone run the `--import` step before `--script`, otherwise Godot has not registered the global
`class_name` scripts. The headless test exits with code 1 on failure. It reports leaked ObjectDB instances at exit
because the test quits before the freed renderer drains; that is a test-harness artifact, not a runtime error.

## 6. Limits and next work

1. Look at the map on screen, then tune prop density and cliff silhouettes.
2. Retune movement, preparation radius and Roman timing for 3.44 × 4 m tiles.
3. Add the remaining interactive kinds only if the Godot planner grows counterparts; do not fake them in the exporter.
4. Register the scenario in the campaign selection layer when the campaign owns one; the data shape is ready.
5. Keep the 3D demo frozen as an archive of the toolkit's own viewer.
