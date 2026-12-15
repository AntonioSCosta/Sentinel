# SENTINEL: Eagles' Road — 2D Tactical Prototype (V0.1)

Isolated Godot 4.7.2 2D strategic pivot prototype for **Sentinel** (Lusitanian guerrilla resistance, 147 BC).

## Quick Launch
- Run `Play-Eagles-Road.bat` (Windows local launcher), or open `project.godot` in Godot 4.7+.
- Standalone Windows release build exported via preset `"Windows Desktop"`.

## Automated Validation & Benchmark
```powershell
& "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --script res://tools/test_sentinel_2d.gd
```

## Mountain Pass playtest

A standalone playable scene imports the toolkit's Mountain Pass Ambush into this project, with no second renderer or
combat engine:

- `SENTINEL-MOUNTAIN-PASS-PLAYTEST.bat` in the repository root, or
- `godot --path experiments/godot-sentinel-2d --resolution 1600x900 res://scenes/mountain_pass_playtest.tscn`.

The scene starts in preparation with eight anchors, three presets and five squads. Begin with `Enter`. Right-click an
exit marker to withdraw; when the last squad leaves, the battle ends with the runtime's result screen. `F1` lists the
controls.

Playtest notes, controls, screenshots, the recording and known limits: `docs/PLAYTEST.md`.

## Oxthraca playable exploration

`scenes/oxthraca_exploration.tscn` makes the Ruins of Oxthraca playable with the existing map, renderer, Vau figures and
camera. Viriato walks the settlement, reads ten persistent discoveries and leaves by one of three exits with a valid
`sentinel.location.exit` v1 result. There is no combat, loot or battle timer.

```powershell
# or run Play-Oxthraca.bat
godot --path experiments/godot-sentinel-2d --resolution 1280x720 res://scenes/oxthraca_exploration.tscn
```

WASD or arrows walk, the wheel zooms the follow camera, `E` or `Space` reads a discovery or leaves, Esc closes.
Discoveries persist in `user://oxthraca/visit_state.json`; the last exit result is `user://oxthraca/exit_result.json`.

`scenes/oxthraca_preview.tscn` remains as a camera-only visual preview of the same place. Scenario, screenshots and
art handoff: `docs/OXTHRACA.md`. Playable details: `docs/OXTHRACA-PLAYABLE.md`. Campaign handoff:
`docs/OXTHRACA-INTEGRATION.md` and `contracts/location_scene.v1.md`.

## Imported scenarios from the tactical toolkit
The repository's offline toolkit authors maps in metres, then exports them as
`sentinel.godot2d.scenario/1` (64 × 40 tiles at 16 px). This project loads that file into the existing map,
navigation, preparation planner and battle simulation. It adds no renderer, combat or campaign rules.

```sh
# repository root
node tools/sentinel-map-tool.mjs godot2d          # writes data/scenarios/mountain-pass-ambush.json
```

```gdscript
var data := ScenarioMapLoader.load_file("res://data/scenarios/mountain-pass-ambush.json")
var map := EaglesRoadMap.new()
var report := ScenarioMapLoader.apply(map, data)  # fills kind/elev/cost/cover, props, road, exits, anchors
if report["ok"]:
    var sim := BattleSim2D.new(map, Nav2D.new(map), G4Planner2D.new(map))
    sim.start_new(147, false, "", ScenarioSource2D.battle_scenario(data, map))
```

On a fresh clone, import once before running a script by path (Godot 4.7 registers global classes during import):

```powershell
& "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --import
& "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --script res://tools/test_scenario_import.gd
```

`test_scenario_import.gd` checks the tile map, reachability of every objective and exit, preparation placement, the
preparation budget, the five band groups and four Roman groups, battle steps, extraction through an imported exit and
the renderer setup: 28 checks. Objectives are carried as metadata: the battle has no objective runtime.

`test_playtest_flow.gd` plays preparation → battle → withdrawal through the exits → result. `test_playtest_combat.gd`
fights first, then withdraws, and prints the verdict. Both use the real simulation, not mocks.

Compatibility details: `docs/TOOLKIT-COMPATIBILITY.md`. Authoring workflow: `docs/tactical/toolkit/AUTHORING-WORKFLOW.md`.
Hybrid combat proposal: `docs/HYBRID-COMPATIBILITY-PROPOSAL.md`.

## Regenerating Pixel Art & Retro SFX
```powershell
python tools/build_pixel_art.py
python tools/build_sfx.py
```
