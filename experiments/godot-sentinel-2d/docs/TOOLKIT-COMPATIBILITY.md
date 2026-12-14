# Tactical toolkit → Godot 2D compatibility report

Branch: `compat/tactical-toolkit-godot-2d`, from `origin/feature/sentinel-world-expansion-v3` (`f1a5f00`).
Toolkit commits cherry-picked unchanged. No merge into `main`; the legacy 3D demo is preserved but not developed.

Status: the offline authoring pipeline is accepted as a technical direction. The imported Mountain Pass is playable in
a standalone scene and has passed visual and gameplay validation. It is not a campaign feature.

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

All expected branches exist on `AntonioSCosta/Sentinel`. Access was never blocked. The earlier "unavailable" state was
a stale local clone: the fetch refspec was already correct, but no fetch had run since those branches were pushed.
`git fetch origin --prune` added the missing objects (126 remote refs). `63185d2` from the brief is an ancestor of the
hybrid tip `070cb95`.

Base: `feature/sentinel-world-expansion-v3` (`f1a5f00`), the newest 2D line with the battle scene, navigation,
preparation planner and the 64 × 40 Eagles' Road map.

## 2. Assessment (P2)

| Concern | Active Godot 2D | Toolkit export | Verdict |
| --- | --- | --- | --- |
| Terrain | `EaglesRoadMap` arrays: 64 × 40 `kind`, `elev`, `cost`, `cover`, 16 tile kinds | Majority resampling plus rock-component and trail handling | Works |
| Elevation | Tier 0 water, 1 valley, 2 ridge; renderer tint and cover | Ridge from the upper height band; ridge adds cover and cost | Works, visually subtle |
| Navigation | `Nav2D` reads `cost`/`reach`; reachability from road waypoint 2 | Cost table mirrors existing values; loader recomputes reachability | Works |
| Collision | Impassable tiles (cost 0); no physics bodies | Rock walls and crags stay impassable; roads and trails stay open | Works for units |
| Object identifiers | Anchor ids, exit ids, prop art ids | Toolkit ids kept verbatim | Works |
| Interactive objects | Planner kinds `obstruction`, `screen`, `withdrawalMark` | Barricade/trap → obstruction; concealment → screen; extraction → withdrawalMark | Partial: watchtower, rock formations, campfire, abandoned equipment have no counterpart |
| Scenario selection | `ScenarioConfig2D` dictionary for `BattleSim2D` | `ScenarioSource2D` emits the same shape | Works programmatically; not in the campaign menu |
| Astra art | `MapRenderer2D` prop ids and cliff bands | Only existing ids, plus `jar` for abandoned equipment | Works, no new atlas |

A JavaScript offline exporter is the right seam: it authors data, and the Godot runtime consumes it. No GDScript
rewrite of the toolkit was done.

## 3. What is in the branch (P3–P5)

| File | Role |
| --- | --- |
| `src/tactical/toolkit/godot2d-export.js` | `sentinel.godot2d.scenario/1` exporter |
| `tools/sentinel-map-tool.mjs` | `spec`, `godot2d --in`, `godot2d --out` |
| `experiments/godot-sentinel-2d/data/scenarios/mountain-pass-ambush.json` | Committed export |
| `scripts/world/scenario_map_loader.gd` | Applies an export to an existing `EaglesRoadMap`; trails and reachability |
| `scripts/sim/scenario_source_2d.gd` | Builds the `BattleSim2D` scenario dictionary |
| `scenes/mountain_pass_playtest.tscn` | Standalone playable scene; loads the export through `main.gd` |
| `scripts/main.gd` | Guarded import path: `imported_scenario_path` or `--scenario=`; no change to built-in scenarios |
| `scripts/world/map_renderer.gd` | River only when water exists; authored trail polylines instead of the tile heuristic |
| `scripts/world/eagles_road_map.gd` | `trail_waypoints` field |
| `tools/test_scenario_import.gd` | 28 import and runtime checks |
| `tools/test_playtest_flow.gd` | Preparation → battle → extraction → result |
| `tools/test_playtest_combat.gd` | Fight, then withdraw; reports verdict and losses |
| `tools/record_playtest.gd`, `tools/playtest_gif.py` | Scripted recording and assembly |
| `SENTINEL-MOUNTAIN-PASS-PLAYTEST.bat` | Desktop launcher |

### Current export

Mountain Pass: 64 × 40 tiles; 303 props; 232 cliff faces; 8 preparation anchors; 2 exits; 3 objectives; 5 band groups;
4 Roman groups. Ridge tiles: 536. Road: 8 waypoints. Trails: 2 authored polylines.

Mapping decisions:

- Field 220 × 160 m → 64 × 40 tiles, about 3.44 × 4.00 m per tile.
- Thin rock walls would lose a majority vote, so three rock samples out of nine keep them. Each wall component is
  normalised to one top/bottom band so the renderer joins it into a continuous cliff.
- Trees are denser in `souto`, scattered on heather and grass, and removed in small clearings at spawns, anchors,
  objectives, exits and the road corridor. This fixes soldiers hidden under canopies.
- Objectives are metadata. A marker on rock is snapped to the nearest open tile and records `snapped_from`.
- `end_mode: "clear"` is set because this scenario has no carts for the default convoy end rule.

## 4. Validation (P4)

Godot 4.7.2, Forward+, NVIDIA GTX 1060, real window and renderer:

```
test_scenario_import.gd     28 passed, 0 failed
test_playtest_flow.gd        9 passed, 0 failed   (TACTICAL WITHDRAWAL in 11.6 s)
test_playtest_combat.gd      mode=ended, TACTICAL WITHDRAWAL, 18.3 s, 14 extracted, 10 dead
test_integration_2d.gd      23 / 23 passed
node --test tests/tactical-toolkit.test.mjs   21 passed
```

Playtest evidence: `docs/playtest/` (six screenshots, extraction frame, 20 s WebP recording) and `docs/PLAYTEST.md`.
The scripted run completes a basic encounter by withdrawing through the imported exits. It is not a victory.

## 5. Visual validation

Verified on screen, compared with O Vau:

- Terrain composition is natural; the authored trail replaced the blocky heuristic fills.
- Cliff walls are continuous escarpments after band normalisation. They are still low, because the source wall is about
  two 4 m tiles thick.
- Paths and entrances read clearly; the road corridor is free of canopy.
- Vegetation is dense in the forests and scattered elsewhere; 303 props.
- Prop scale matches the Vau set; trees are large, as in O Vau.
- Elevation is tinted and adds cover, but the tint is subtle.
- Soldiers are visible in clearings and on the road; forest interiors can still hide them.
- Empty meadow remains in the north-west; it is plausible for a pass, not a defect.

Remaining visual work belongs to Astra: taller crags, darker grade, better density and final assets.

## 6. Hybrid combat compatibility (P3)

Read-only review of `experiment/sentinel-2d-hybrid-combat-v2` (`070cb95`): the hybrid sim accepts the map, but builds a
fixed O Vau encounter with hardcoded tiles, fixed roster and its own traps/groves/cairn. It does not read toolkit
anchors, exits or scenarios. Its high-ground check treats every land tile as high ground.

Proposal, interface and test plan: `docs/HYBRID-COMPATIBILITY-PROPOSAL.md`. No hybrid file was modified.

## 7. Authoring workflow (P4)

`docs/tactical/toolkit/AUTHORING-WORKFLOW.md` documents the spec → validate → `godot2d` → preview → test loop, the
fields that shape terrain, routes, structures and objectives, and the separation of visual assets, tactical properties
and campaign consequences.

## 8. Limits

- Objectives have no victory runtime; the HUD shows the battle's real condition.
- Unsupported object interactions are reported in `mapping.unsupported` and are not presented as functional.
- No campaign menu entry, save, rewards or progression.
- Balance is not tuned for 3.44 × 4 m tiles; the scripted fight loses ten band members.
- The visual pass is provisional; final art direction is Astra's.
- The legacy 3D viewer is preserved but not developed.

## 9. Integration

```sh
node tools/sentinel-map-tool.mjs spec mountain-pass-ambush --out work/mp.json
node tools/sentinel-map-tool.mjs godot2d --in work/mp.json
godot --path experiments/godot-sentinel-2d res://scenes/mountain_pass_playtest.tscn
```

On a fresh clone run `godot --headless --path experiments/godot-sentinel-2d --import` before `--script`, so global
class names are registered. The headless tests exit with code 1 on failure. They report leaked ObjectDB instances at
exit because the test quits before the freed renderer drains; this is a harness artifact.
