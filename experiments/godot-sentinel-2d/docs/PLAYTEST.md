# Mountain Pass playtest

Standalone demonstration of the imported **Mountain Pass Ambush** in the existing Godot 2D runtime. The map comes from
the offline toolkit export; the renderer, navigation, preparation planner, combat and HUD are the project's own.

## Launch

Double-click `SENTINEL-MOUNTAIN-PASS-PLAYTEST.bat` in the repository root, or run:

```powershell
& "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe" `
  --path experiments/godot-sentinel-2d --resolution 1600x900 `
  res://scenes/mountain_pass_playtest.tscn
```

The scene loads `data/scenarios/mountain-pass-ambush.json`. Another export can be previewed without editing the scene:

```powershell
godot --path experiments/godot-sentinel-2d res://scenes/mountain_pass_playtest.tscn -- --scenario=res://data/scenarios/other.json
```

## Controls

| Action | Control |
| --- | --- |
| Pan / zoom | WASD or arrows · mouse wheel · middle-drag (or Alt+left-drag) |
| Select squads | Left-click, drag a box, `1`–`5`, `6` for all |
| Move / attack / withdraw | Right-click ground, a Roman group, or inside an exit marker |
| Face or queue an order | Right-drag · Ctrl+right-click |
| Preparation anchors | Click an anchor row or the anchor on the map; right-click places the selected squad |
| Presets | Buttons at the top of the preparation drawer |
| Begin battle | `Enter` or the button in the drawer |
| Pause / speed | `Space` · top-bar speed button |
| Ambush signal / rally | `B` |
| Disengage | `E` |
| Hold / withdraw / cancel / gait | `H` / `R` / `X` / `G` |
| Formation | `Tab` |
| Help / sky / sprite size | `F1` / `F6` / `F7` |

## What the demo proves

- The imported terrain, road, trail, cliffs, forest and heather are drawn by `MapRenderer2D` with the existing Vau art.
- Five band groups start on imported spawn points; four Roman groups march the imported road.
- All eight preparation anchors are selectable and within the planner budget; squads can take position on them.
- Three routes exist: the pass road, the north goat path and the south forest track. Navigation reaches all three
  objectives and both exits.
- Concealment and cover come from imported `cover` values. Ridge tiles (elevation 2) give cover and cost more to cross.
- Exit markers work: a squad ordered into an exit withdraws and leaves the field. When the last squad leaves, the
  encounter ends with the runtime's own result screen.
- A full scripted run ends after 18.8 s of battle time with **TACTICAL WITHDRAWAL**, 14 of 24 band members extracted,
  10 fallen, 3 Romans dead and 2 promotions. It is a withdrawal, not a victory.

## Validation

```
godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_scenario_import.gd
   28 passed, 0 failed
godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_playtest_flow.gd
    9 passed, 0 failed   (prep -> battle -> every living squad extracts -> TACTICAL WITHDRAWAL in 11.6 s)
godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_playtest_combat.gd
    mode=ended verdict=TACTICAL WITHDRAWAL after=18.3s extracted=14 dead=10
node --test tests/tactical-toolkit.test.mjs
    21 passed, 0 failed
```

The existing integration suite still passes 23/23.

## Visual review

Compared with the O Vau reference (`06-ovau-reference.png`), on the real renderer:

| Check | Observation | Action taken |
| --- | --- | --- |
| Natural composition | First export had blocky beige trail fills and broken rock slabs | Authored trail polylines replace the renderer's tile heuristic; rock components are normalised to one band per wall |
| Cliff transitions | Walls were rows of 16 px slabs with grass gaps | Each wall now uses one dominant top/bottom row, so the renderer joins it into a continuous escarpment |
| Paths and entrances | Road and trail are readable; the road corridor is clear of canopy | Trees within 30 px of the road centre are removed; the trail is a real polyline |
| Vegetation | Sparse compared with O Vau | Forest density raised; heather scattered on heather and grass; 303 props total |
| Prop scale | Trees, bushes and boulders match the Vau set; trees are large but consistent with O Vau | No custom scale |
| Elevation | Ridge tiles are tinted and give cover, but the tint is subtle at overview zoom | Elevation is data-driven from the upper height band; cliff walls are the main readable height |
| Soldier visibility | Units were hidden under canopies | Small clearings at spawns, anchors, objectives and exits; road corridor cleared |
| Empty terrain | Open meadow remains in the north-west and centre | Some openness is correct for a pass; heather now breaks it up |
| Obstacles | Cliff faces and crags block movement; navigation routes around them | Verified by reachability checks and the played withdrawal |

Remaining visual limits:

- Cliff walls read as low escarpments, not tall crags. The source wall is about 9 m thick, which is two 4 m tiles.
- Daylight is the default and the palette is brighter than the "dark, raw" target. `F6` cycles rain and night; Astra owns
  the final grade and assets.
- Trees still overlap adjacent tiles and can hide units outside the clearings.
- Distances use 3.44 × 4.00 m tiles; movement and preparation radii are not retuned for the new scale.
- Art is provisional Vau art. No new assets were made.

## Images and recording

| File | Content |
| --- | --- |
| `playtest/01-overview.png` | Whole imported field, UI hidden |
| `playtest/02-north-cliff.png` | Continuous north wall, road and squads |
| `playtest/03-south-cliff.png` | South wall and forest track |
| `playtest/04-preparation.png` | Real HUD, eight anchors and presets |
| `playtest/05-battle.png` | Barricades placed, Romans routed, officer slain |
| `playtest/06-ovau-reference.png` | The existing O Vau map at the same camera for comparison |
| `playtest/07-extraction.png` | Withdrawal order in progress |
| `playtest/mountain-pass-playtest.webp` | 20 s scripted playtest: preparation, fight, withdrawal, result screen |

## What is not functional

- The three toolkit objectives are metadata. The HUD tracker shows the battle's real condition
  ("Break the Roman band: N left"), not the toolkit markers.
- Watchtower, rock formations, campfire and abandoned equipment have no interactive counterpart. They are terrain,
  props or briefing text only.
- There is no campaign selection, save, progression or objective victory rule for this scenario.
- Balance is provisional. The scripted fight loses ten band members before the withdrawal.

Reproduce the recording:

```powershell
godot --path experiments/godot-sentinel-2d --resolution 1280x720 -s res://tools/record_playtest.gd -- --out=<frames-dir>
python experiments/godot-sentinel-2d/tools/playtest_gif.py <frames-dir> mountain-pass-playtest.webp --step 2 --duration-ms 90 --width 800
```

`playtest_gif.py` writes a WebP by extension; it also writes GIF when the output ends in `.gif`.
