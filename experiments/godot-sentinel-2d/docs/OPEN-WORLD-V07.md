# Sentinel — Eagles' Road V0.7 Integrated Vertical Slice

Branch `integration/sentinel-open-world-v07`, built on V0.6 (`integration/sentinel-open-world-v06`, `c5654c4`).
`main` is untouched, Sentinel 3D is untouched, and no Meshy credits were spent. The game is English only, with no
language selector.

Launcher: `SENTINEL-OPEN-WORLD-V0.7.bat`. It plays the checkout in `C:\Users\joseb\sentinel-2d-v07` (it offers to clone
the branch there when it is missing), or the standalone exe placed beside it. Menu: 1 new campaign, 2 continue,
3 the journey seed (49), 4 the standalone exe, 5 Oxthraca on its own, 6 hybrid combat on its own, 7 tactical practice.
`SENTINEL-OPEN-WORLD-V0.7.bat exe` starts the exe directly and needs no Godot install.

## Merged in

| Source | Head | Merge base | What it brings |
|---|---|---|---|
| `feature/sentinel-oxthraca-playable` (Freebuff) | `ce3c95a` | `365e3c7` | Oxthraca as a walkable place: discoveries, exits, visit contract |
| `feature/sentinel-hybrid-combat-v3-pacing` (Antigravity) | `87ed448` | `16564d5` | Hybrid Combat V3: stamina, cohesion, local morale, O Vau and Mountain Pass |
| Visual V0.5 (Astra) | `c48fd07` | — | already in V0.6 |

Antigravity's V3 parameters are merged as they are: nothing was rebalanced.

## Commits

| Commit | What |
|---|---|
| `c7bd6ae` | merge of Oxthraca playable |
| `9bbf581` | merge of Hybrid Combat V3 |
| `b6d018d` | campaign battles run on V3, at O Vau or the Mountain Pass by encounter data |
| `59c4b04` | Oxthraca playable from the campaign, discoveries kept in the save |
| `838803f` | reorganise-on-arrival test: root cause and fixture fix |
| `0ef3eb1` | Godot 2D exporter reproduces V3's corrected start points |
| `4e79dca` | the reproducible journey, fades, one panel at a time, launcher |

## P1 — Hybrid Combat V3 in the campaign

- The encounter card offers **Fight** (V3) and **Previous engine (O Vau)**, the V0.6 engine kept as the fallback.
- `HybridCampaignAdapter.to_encounter` builds the battle from the real company: each warrior keeps their id, name,
  health, xp and equipment; groups become "Band N" squads; Roman forces fill the ground's Roman posts.
- The battlefield comes from the encounter data (`battlefield` in the request, set from `world_rules.json` by terrain):
  no battlefield means O Vau; `mountain_pass` is playable for ambushes and open field in hills and mountains. An
  unknown battlefield, or a column assault on a ground with no cart post, is **refused** (`battlefield`,
  `no_cart_on_ground`, `no_roman_post`) and the card falls back to the previous engine; it is never silently replaced.
- Results go back through the encounter contract v1 with its receipt, so they apply exactly once. A panic rout is a
  defeat; a withdrawal ordered by the player is a withdrawal. In the campaign the band may break away at any time.
- Tests: `tests/campaign/hybrid_provider_test.gd` (both grounds, roster identity, rank to xp, invalid data refused, rout
  versus withdrawal, defeat, withdrawal).

## P2 — Oxthraca from the campaign

- Oxthraca's `local_scene` is `playable`. At the place the action is **Enter** (not Investigate); the abstract search
  is refused with `needs_scene`, so finds cannot be taken twice by two routes.
- `Commands.visit` checks the same conditions as a search (time, distance, already explored) and opens a visit with a
  real visit id through `Locations.enter`. The scene runs embedded in the game (no extra process, no file IO): it gets
  the campaign entry, the weather and hour, and the discoveries already made **from the save**.
- Leaving by an exit returns to the map. `LocationSceneAdapter.to_result` turns the discoveries read into the place's
  finds; the result is applied once with a receipt and autosaved. A pending visit survives a reload and applies once.
- The save is the only discovery store in a campaign: a standalone session's file is not read or written, and nothing
  leaks between campaigns or slots (tested with a planted standalone file and a second campaign).
- Tests: `tests/campaign/oxthraca_visit_test.gd` (6), `tools/test_oxthraca_campaign.gd` (23, through the real game).

## P3 — Presentation

- 160×104 world, V0.6 speeds, contextual panel and Visual V0.5 unchanged.
- A short fade (0.55 s) when a battle or a place opens or closes.
- One panel at a time: the place panel hides while an encounter card or the company roster is open, and a new
  encounter closes the company roster (reopened, the roster covers the card instead of sharing the screen).
- The result ribbon says "Oxthraca explored on foot" after a visit; the visit's end card says "YOU LEAVE OXTHRACA"
  and "[E] Return to the map". The in-scene hint no longer shows Esc in a campaign.

## P4 — The journey, seed 49

`tools/journey_v07.gd` plays a new campaign from `scenes/main.tscn` with `--seed=49`. It uses only what a player can
do: map clicks, the place actions, keys (speed, Tab, F5, F9), walking keys in Oxthraca, the encounter card, battle
orders and the battle's own end. There is no teleport and no state injection. 30 checks; with `--fixed-fps 30` the
run is frame-identical every time. Without a fixed frame rate the timing follows the clock: it still passes (27 checks,
the second encounter does not happen on that path).

| Time | Step |
|---|---|
| 0.7 s | Start |
| 2.2 s | Travel to the ford settlement (Vau) |
| 3.5 s | Recruit and buy (13 to 15 warriors, food 60 to 62) |
| 6.2 s | Ask the inhabitants: a rumour of Oxthraca |
| 8.2 s | March to Oxthraca |
| 15.7 s | Enter Oxthraca |
| 17.2 s / 20.9 s / 26.0 s | Gate stone, cold hearth, chief's house |
| 30.5 s | Leave by the west track (3 finds, +14 silver) |
| 39.6 s | Back on the map |
| 47.3 s | Roman encounter, open field, ground O Vau |
| 51.3 s | Fight (V3) |
| 71.6 s | Victory (18 s of battle) |
| 79.6 s | Consequences: victory, 15 warriors, none fallen |
| 83.6 s | Save (F5) and load (F9): state digest identical |
| 86.9 s | The two survivors of the same patrol meet the band again a day later: withdraw |
| 91.4 s | March on |

Reproduce, headless:

```sh
godot --headless --fixed-fps 30 --path experiments/godot-sentinel-2d --script res://tools/journey_v07.gd -- --seed=49
```

Footage (rendered, 1600×900):

```sh
godot --path . --rendering-method gl_compatibility --resolution 1600x900 --fixed-fps 30 \
  --write-movie journey.avi --script res://tools/journey_v07.gd -- --seed=49
```

Stills, a 960×540 copy of the footage and the run's log: `production/qa/evidence/open-world-v07/`.

Two faults found by watching the footage, both fixed with a check seen failing first: the company roster and a new
encounter card were on screen together (`hud.gd`); and the journey compared the F9 load ten frames late, when a moving
world had already ticked on (F9 does not pause), so it now compares in the frame of the load.

## P5 — Tests and the reorganise-on-arrival defect

`tools/test_sentinel_2d.gd` failed its reorganise-on-arrival check since Tactical V2 (`22c5597`; it passed at
`baa37c3`). Root cause: the Romans now reach the Stags within 12 s; at the order the Stags were already 3 of 5 and all in
melee, they died during the reorganisation, and `_step_group` returns early for a group with no one alive, so its phase
stayed `reorg` forever. The test measured a dead group. The fixture now picks a whole group with no target (asserted as
a precondition), moves it 48 px away from the Romans and checks that it holds with no losses. The engine is unchanged;
a mutation that never ends the reorganisation makes the test fail.

The toolkit test `godot2d-export` failed on `87ed448` itself (21/22): V3 corrected three Mountain Pass start points and
one barricade anchor in the Godot data but not in the exporter. `src/tactical/toolkit/godot2d-export.js` now applies the
same corrections (`GODOT2D_START_FIXES`, each with `snapped_from`), as the V3 handoff asks.

## Checks run (final commit)

| Suite | Result |
|---|---|
| Campaign (`tests/campaign/run_tests.gd`) | 94/94 |
| `test_hybrid_combat` | 42/42 |
| `test_oxthraca_campaign` | 23/23 |
| `test_oxthraca_exploration` | 68/68 |
| `test_oxthraca_scenario` | 22/22 |
| `test_scenario_import` | 28/28 |
| `test_landscape` | 0 errors |
| `test_integration_2d` | 23/23 |
| `test_open_world_v03` | 57/57 |
| `test_sentinel_v2` | 17/17 |
| `test_sentinel_2d` | 33/33 |
| Journey seed 49, headless `--fixed-fps 30` | 30/30 |
| Journey seed 49, headless, free timing | 27/27 |
| Journey seed 49, rendered (the footage) | 30/30 |
| `e2e_flow`, `e2e_hybrid` rendered | 0 failed |
| Toolkit (at `4e79dca`) | 22/22 |
| `map-tool validate` (at `4e79dca`) | valid |
| `npm test`, repo root (at `4e79dca`) | 899/899 |

These show that the pieces connect and stay deterministic. They do not show that the game is fun.

## Windows exe

`export_presets.cfg` is ignored by the repository's `.gitignore`, so it is not committed. To rebuild, create it in
`experiments/godot-sentinel-2d/` with:

```ini
[preset.0]
name="Windows Desktop"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter="data/*.json"
exclude_filter="tools/*, tests/*"
export_path="build/SENTINEL-EaglesRoad-V0.7.exe"

[preset.0.options]
binary_format/embed_pck=true
binary_format/architecture="x86_64"
texture_format/s3tc_bptc=true
application/modify_resources=false
application/file_version="0.7.0.0"
application/product_version="0.7.0.0"
application/product_name="SENTINEL: Eagles' Road"
```

Then, with Godot 4.7 and its export templates installed:

```sh
godot --headless --path . --export-release "Windows Desktop" build/SENTINEL-EaglesRoad-V0.7.exe
```

The exe built here from the final tree is 115,941,032 bytes, PE32+ x86-64 GUI, with the pack embedded. On Linux the same
pack ran without errors (18 places, 40 sites, 13 warriors, Oxthraca and the Mountain Pass present, tools and tests
left out). It was **not** run on Windows.

## Known limitations

- No Windows or GTX 1060 run from here. The exe is checked as a file and its pack on Linux only. The GTX 1060 figures
  in `HYBRID_V3_HANDOFF.md` are Antigravity's own.
- V3 is not rebalanced and awaits a gameplay decision.
- The previous engine is the fallback and only knows O Vau.
- The battle in the footage is played by a script (one attack order). Tests and footage do not prove fun.
- The Oxthraca ruins battlefield is still pending; encounters there use the Mountain Pass.
- The Mountain Pass has no cart post, so column assaults stay at O Vau.
- In the previous engine, a group wiped out during a reorganisation keeps its `reorg` phase (harmless, it has no one).
- Oxthraca's sky is always rain, whatever the campaign's weather.
- Quitting the game mid-visit loses that visit's reads (the visit itself is reopened from the save).
- Once all 10 discoveries are read the place reports nothing left.
- The `pt-PT` catalogue is not in parity; the new strings fall back to English.
- `export_presets.cfg` is not in the repository (see above).
