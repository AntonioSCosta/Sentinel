# SENTINEL: Eagles' Road — 2D Tactical Prototype (V0.1)

Isolated Godot 4.7.2 2D strategic pivot prototype for **Sentinel** (Lusitanian guerrilla resistance, 147 BC).

## Quick Launch
- Run `Play-Eagles-Road.bat` (Windows local launcher), or open `project.godot` in Godot 4.7+.
- Standalone Windows release build exported via preset `"Windows Desktop"`.

## Automated Validation & Benchmark
```powershell
& "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --script res://tools/test_sentinel_2d.gd
```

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

`test_scenario_import.gd` checks the tile map, reachability of every objective and exit, the preparation budget,
the five band groups and four Roman groups, 120 battle steps and the renderer setup. It does not review art direction
or a played session. Objectives are carried as metadata: the battle has no objective runtime.

Compatibility details and limits: `docs/TOOLKIT-COMPATIBILITY.md`.

## Regenerating Pixel Art & Retro SFX
```powershell
python tools/build_pixel_art.py
python tools/build_sfx.py
```
