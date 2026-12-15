# Oxthraca: playable exploration V1

Oxthraca is now a playable location. Viriato walks the ruined settlement under direct control, reads its ten
discoveries, keeps what he has read between visits and leaves by one of the three authored exits. The visit returns a
valid `sentinel.location.exit` v1 document to the campaign. There is still no exploration engine, no combat and no
campaign write-back in this scene.

## Launch

```powershell
# from the repository root
experiments\godot-sentinel-2d\Play-Oxthraca.bat

# or
godot --path experiments/godot-sentinel-2d --resolution 1280x720 res://scenes/oxthraca_exploration.tscn
```

The older camera-only preview remains at `res://scenes/oxthraca_preview.tscn` for a clean overview of the place.

## Controls

| Input | Action |
| --- | --- |
| `W A S D` or arrow keys | Walk Viriato. He slides along walls and slows on rough ground. |
| Mouse wheel | Zoom the follow camera, 1.35× to 2.8×. |
| `E` or `Space` | Read the discovery in reach, or leave through the exit zone. |
| `Esc` | Close the standalone window. |

The camera follows Viriato with smoothing. It never needs panning. The HUD shows only the title, the controls, the
discovery count, a context prompt, the note of a read place and the end card.

## The visit

1. Viriato starts on the south causeway at the authored spawn.
2. Walking within 32 px of a discovery changes the prompt to `[E] <label>`. `E` shows the authored note and records the
   discovery. A second read shows `read before` and changes no state.
3. Standing in an exit zone changes the prompt to `[E] Leave by the <name>`. `E` closes the visit, writes the result
   and shows the end card.
4. The scene writes only its own discovery file and the return document. The campaign applies the result once.

There is no battle timer, no Roman column, no automatic encounter and no loot. The place is quiet by design.

## Files

| File | Purpose |
| --- | --- |
| `scenes/oxthraca_exploration.tscn` | Playable scene. |
| `scripts/exploration/location_scene_2d.gd` | Reusable local scene: export, renderer, camera, proximity, exits, result. |
| `scripts/exploration/exploration_avatar_2d.gd` | Viriato: Vau walk frames, map passability, ground speed. |
| `scripts/exploration/location_visit_state.gd` | Persistent discovery file per location. |
| `scripts/exploration/location_hud.gd` | Quiet text HUD. |
| `scripts/exploration/location_scene_contract.gd` | Entry and return documents. |
| `tools/test_oxthraca_exploration.gd` | 68 gameplay, persistence, contract and determinism checks. |
| `tools/record_oxthraca_exploration.gd` | Real gameplay recording tour. |
| `contracts/location_scene.v1.md` | Handoff contract for the campaign and for Claude. |

## Persistence

- Discovery file: `user://oxthraca/visit_state.json` (format `sentinel.location.scene.state/1`).
- Exit result: `user://oxthraca/exit_result.json` (the last `sentinel.location.exit` v1 document).
- The file stores stable ids in authored find order and a visit count. It stores no rewards, health, time or inventory.
- A new visit reads the same file: read places are labelled `read before`, the counter keeps the total and no discovery
  is awarded twice.
- Delete the file to reset the place for a fresh demonstration.

## Exits

| Id | Name | Where |
| --- | --- | --- |
| `west-track` | west track | west orchard road |
| `east-track` | east track | east postern road |
| `hidden-cleft` | hidden cleft | narrow cut behind the north scarp |

Each exit is marked by two low, worn threshold stones and a trodden line. They are not glowing portals.

## Return to the campaign

The scene builds the result with `LocationSceneContract.exit_result`:

```json
{
  "contract": "sentinel.location.exit", "contract_version": 1,
  "visit_id": "visit-0003", "outcome": "done", "taken": [], "hurt": [], "hours": 1.5,
  "provider": { "id": "oxthraca_local_scene", "version": 1, "is_abstract": false,
    "scene_contract": "sentinel.location.scene/1", "location": "oxthraca", "exit": "west-track",
    "discovered": ["oxthraca-ruins.discovery.cold-hearth"], "discovered_finds": [0] }
}
```

`taken` stays empty: this scene grants no loot. The campaign may map `provider.discovered_finds` through its own offers
and rules, then call `Locations.apply`. The test checks the result with the campaign's real `Locations.validate`.
The scene can also load the frozen entry document directly (`entry_path`), so an adapter can launch it with the exact
campaign visit id, spawn and discovery list. Full contract: `contracts/location_scene.v1.md`.

## Reuse

`LocationScene2D` is the reusable part. An occupied village, a sanctuary or another ruin needs only:

1. an exploration export with `exploration.location`, `spawn`, `discoveries` and `exits`;
2. a scene that sets `scenario_path`, `state_path`, `exit_path`, `visit_id` and the title;
3. stable discovery ids and `find` indexes that match the campaign's place spec.

No second campaign system, controller stack or renderer is added.

## Real gameplay footage and stills

The recording uses the real scene, the real controller and the real renderer. The tour walks from the south causeway
to the gate stone, the cold hearth, the empty granary and the chief's house, zooms out and back in, then leaves by the
west track.

| File | Moment |
| --- | --- |
| `docs/oxthraca-playable/playable-walkthrough.gif` | Compact 15 s visit, 94 frames. |
| `docs/oxthraca-playable/01-arrival.png` | Arrival on the south causeway. |
| `docs/oxthraca-playable/02-gate-stone.png` | Gate stone prompt. |
| `docs/oxthraca-playable/03-cold-hearth.png` | Cold hearth note. |
| `docs/oxthraca-playable/04-granary.png` | Empty granary prompt. |
| `docs/oxthraca-playable/05-west-exit.png` | West track exit prompt. |
| `docs/oxthraca-playable/06-visit-closed.png` | End card with the visit result. |

To record again:

```powershell
godot --path experiments/godot-sentinel-2d --resolution 1280x720 `
  -s res://tools/record_oxthraca_exploration.gd -- `
  --out=C:/Temp/oxthraca-frames --stills=experiments/godot-sentinel-2d/docs/oxthraca-playable
python tools/playtest_gif.py C:/Temp/oxthraca-frames `
  experiments/godot-sentinel-2d/docs/oxthraca-playable/playable-walkthrough.gif --step 2 --duration-ms 133 --width 800
```

## Checks

```powershell
godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_oxthraca_exploration.gd
godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_oxthraca_scenario.gd
node tools/sentinel-map-tool.mjs validate --in experiments/godot-sentinel-2d/data/scenarios/oxthraca-ruins.spec.json
node --test tests/tactical-toolkit.test.mjs
```

Results on this branch:

- Playable exploration: 68 passed, 0 failed. Includes movement, collision, follow camera, all ten discoveries,
  persistence across visits, all three exits, the canonical result, `Locations.validate`, the entry document,
  determinism and a clean first visit.
- Scenario/preview check: 22 passed, 0 failed.
- Toolkit validation: valid, 0 warnings.
- Toolkit suite: 22 passed, 0 failed.

## Limits

- No campaign session is wired in this branch. The result is written to `user://oxthraca/exit_result.json`; a campaign
  adapter must pass the real `visit_id`, read that document and call `Locations.apply`.
- Every visit starts at the authored spawn. There is no save of the player's last position.
- The scene uses the rain atmosphere. Day, dusk and fog variants are not exposed.
- Ruin art is provisional: standing huts reuse the `hut` texture, footings and walls are procedural stone. Astra's
  final art brief is `docs/OXTHRACA-ART-HANDOFF.md`.
- There is no combat, no Roman encounter, no timer, no loot and no campaign write.
- The camera-only preview remains separate and unchanged.

## Atmosphere notes

The settlement tells its story through the place, not through exposition: four standing roundhouses and two collapsed
footings around a cold hearth, a fallen gate, an unpruned orchard, a swept granary, a blackened forge, a cairn without
a name and a cart that was never unloaded. The only line of explanation is on the entry title: the reconstruction is
speculative. No fantasy magic, no quest markers, no permanent circles under figures and no second renderer.
