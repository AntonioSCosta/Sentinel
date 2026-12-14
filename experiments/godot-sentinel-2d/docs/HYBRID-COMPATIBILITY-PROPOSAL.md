# Hybrid combat V2 — imported-scenario compatibility proposal

Read-only review of `experiment/sentinel-2d-hybrid-combat-v2` at `070cb95` (or newer). No hybrid file was changed on
`compat/tactical-toolkit-godot-2d`. This document is the handoff for Antigravity and Claude Terminal.

## 1. What the hybrid branch is

`scripts/hybrid/` is a separate stack: `hybrid_main.gd` (scene, input, HUD wiring), `hybrid_sim.gd` (1748 lines,
fighters, morale, traps, direct control), `hybrid_renderer.gd`, `hybrid_hud.gd` and a post-grade shader. It uses the
same `EaglesRoadMap`, `MapRenderer2D`, `TacticalCamera2D` and Vau art as the tactical branch.

The branch does not modify `battle_sim_2d.gd`, `scenario_config_2d.gd` or the map. It adds an isolated experiment.

## 2. Can it consume an imported scenario?

**Map: yes, with one wiring change.** `HybridSim._init(p_map: EaglesRoadMap, p_nav: Nav2D)` (line 235) already accepts
the map object. `hybrid_main.gd:57-59` builds `EaglesRoadMap.new()` and `Nav2D.new(map)` before `HybridSim.new`.
`ScenarioMapLoader.apply(map, data)` can run between those lines, and `MapRenderer2D.setup(map)` will draw the imported
terrain. Imported props use ids the renderer already knows.

**Encounter: no, not yet.** `start_skirmish(mode, seed)` (line 286) builds a fixed O Vau encounter. There is no scenario
parameter and no reader for `sentinel.godot2d.scenario/1`.

Hardcoded assumptions found:

| What | Where | Value / dependency |
| --- | --- | --- |
| Hero anchor | `hybrid_sim.gd:340` | tile `(20, 17)` |
| Three band squads | `:353-355` | tiles `(19,15)`, `(23,25)`, `(22,7)`; roles espadeiro / lanceiro / fundeiro |
| Four Roman groups | `:382-385` | tiles `(28,19)`, `(39,20)`, `(40,29)`, `(31,19)`; velite / legionario; one officer |
| Withdrawal cairn | `:409` | tile `(11,16)`, `nav.project_passable` |
| Traps | `:418-421` | log trap at `(26, road_y-2)`, rock trap `(37,15)`, javelins `(21,15)` and `(26,26)`, brazier `(25,8)` |
| Cover groves | `:412-414` | tiles `(19,15)`, `(23,25)`, `(22,7)` |
| Roman exit | `:1091`, `:1258` | last point of `map.road_waypoints` |
| High ground | `:750` | `map.elevation_at(pos) >= 1` |
| Roster | `:353-355`, `:382-385` | fixed squad names, roles and counts |
| Preparation anchors | — | no use of `map.prep_anchors`, `G4Planner2D`, presets or scenario objectives |

Consequences on an imported map:

- `map.road_waypoints` exists (8 points), so the Roman march and exit have a path.
- Fixed tiles may be forest, cliff, road or outside the pass. Some are projected with `nav.project_passable`; most are
  not. A trap or grove can land on impassable ground or in the wrong chokepoint.
- The cairn at `(11,16)` is not the imported south/north exit. Extraction would not use the authored exits.
- `map.elevation_at()` returns 0 water, 1 valley, 2 ridge. The check `>= 1` treats every land tile as high ground, so
  the advertised +25% ranged / +15% downhill bonus applies everywhere. It should be `>= 2`.
- The hybrid movement, morale and trap rules are its own. Imported `cost`, `cover`, `prep_anchors` and `objectives` are
  ignored unless the encounter is adapted.

## 3. Proposal

Keep one simulator. Add a thin adapter, owned by the hybrid authors, in this order:

### A. Map injection (small, safe)

In the hybrid scene, before `HybridSim.new`:

```gdscript
var data := ScenarioMapLoader.load_file("res://data/scenarios/mountain-pass-ambush.json")
var report := ScenarioMapLoader.apply(map, data)
```

Use `ScenarioSource2D.battle_scenario(data, map)` only as the reference dictionary shape. The hybrid does not need the
tactical `BattleSim2D` scenario keys; it needs its own encounter struct.

### B. Encounter struct

Add `start_encounter(encounter: Dictionary)` to `HybridSim` (or a `HybridScenarioAdapter` that returns the struct).
Suggested keys and source:

| Hybrid field | Source |
| --- | --- |
| `hero` | first `lus_spawns` entry, first role `viriato` |
| `squads[]` | remaining `lus_spawns`: name, roles, positions, heading |
| `romans[]` | `roman_column`: name, roles, positions, scout/officer |
| `withdrawal` | the `withdrawalMark` anchor position, or the nearest `exits[].center` |
| `traps[]` | `prep_anchors` of kind `obstruction`: alternate `log_trap` / `rock_trap`, use `effect.stall_s` and `radius` |
| `groves[]` | `prep_anchors` of kind `screen` |
| `exits[]` | all exported exit rects; the AI must use these, not the last road waypoint |
| `high_ground` | imported `elev == 2`, not `>= 1` |

`javelins` and `brazier` have no toolkit counterpart. Do not invent them for imported maps; leave those arrays empty or
let the hybrid add its own authored kinds later.

### C. Validation instead of projection

For every point: `nav.validate_destination(from, to)` and `map.passable(to)`. If a fixed fallback is used, log which
point moved and why. Fail loudly when a required anchor is unreachable. The current silent `project_passable` on two
points hides bad authoring.

### D. Rules that need a decision

- High ground: change `>= 1` to `>= 2`. Imported ridge tiles already carry extra cover and cost.
- Roman exit: use the authored road end, but verify it is passable; otherwise use the last reachable waypoint.
- Withdrawal: use the authored exit; `map.exits` is the contract. The hybrid's cairn visual can stay.
- Roster: the hybrid's fixed 3 squads are a design choice. Imported spawns may have five groups. The adapter should
  either take the first three plus hero or extend the hybrid HUD to five; that is an Antigravity/Claude Terminal call.
- Preparation: importing `prep_anchors` replaces the hardcoded traps/groves. The hybrid HUD needs an anchor list to let
  the player choose them, or the adapter can preselect all authored anchors.

## 4. Tests to add on the hybrid branch

1. Keep `tools/test_hybrid_combat.gd` at 26/26 on the native O Vau map.
2. New test: apply Mountain Pass, start the adapted encounter, assert hero/squads/Romans/traps/groves are on passable
   tiles and inside the map, run 600 fixed steps without script errors, and assert an exit extraction ends the battle.
3. Assert high-ground bonus is false on `elev == 1` and true on `elev == 2`.
4. Visual check with the Wolf shader on the imported map: wall joins, prop scale, canopy occlusion in the clearings.

## 5. Ownership and coordination

- Hybrid files (`scripts/hybrid/*`, `scenes/hybrid_combat.tscn`, `tools/test_hybrid_combat.gd`): Antigravity and
  Claude Terminal. This branch does not edit them.
- Map loader, exporter and scenario source: this compatibility branch.
- Interface: the `sentinel.godot2d.scenario/1` document and `ScenarioMapLoader`. Any change to those is a shared-file
  review with the hybrid authors.
- Do not duplicate the hybrid simulator or the tactical battle to force compatibility. One adapter, one map loader.
