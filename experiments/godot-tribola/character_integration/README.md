# Tribola M4.1F · Legionary presentation demo

The scene runs on the existing Tribola Valley, Terrain, Water, Vegetation and Atmosphere builders. Roman Heavy and Lusitanian Light are presentation instances. The regular entry point remains `scenes/main.tscn`. The branch is based on `experiment/godot-tribola` at `2e064a4`. Owner Codex.

## Run from the checkout

Run these commands from `experiments/godot-tribola` with Godot 4.7.2 and Python 3.9 or later.

```text
python character_integration/stage_local.py --package <extracted-M3.5-directory> --lab <Character-Lab-V6-directory> --handoff <SENTINEL-M3.4B-HANDOFF-directory>
godot --headless --path . --editor --import
godot --path . --scene res://character_integration/character_demo.tscn
```

| Input | Effect |
|---|---|
| WASD, Shift | Walk relative to the camera, hold Shift to run |
| G | Switch relaxed carry and combat guard |
| H | Cycle the scutum through 95%, 90% and 100% in M4.1F, M4.1E, M4.1D and M4.1C |
| Left mouse button | One visual gladius strike, then return to the selected posture |
| Hold right mouse button | Raise the scutum into an active block |
| C, left/right arrows or middle drag | Tactical or third-person view, camera orbit |
| V | Toggle a close view of the hands, wrists and shoulders |
| B | Switch from M4.1F to M4.1E, then cycle through the earlier Roman poses |
| E, R, Esc | Toggle Roman equipment, reset position, exit |

The Grip GLB and the measured `profiles.mixamo28_grip` are staged privately in `local/`, together with the recovered M2.2 library. They are checked against the handoff's SHA-256 roster. Without the handoff, the demo uses the M4.0 references or the original Tribola soldiers. The Lusitanian stays on its M4.0 setup with the existing Posture V6 idle.

## Handoff and presentation order

- `Catalog` reads the approved M3.5 manifest and all five profiles. Imported `PackedScene` resources are cached. `Presenter` selects the rig, mounts sword and shield, converts axes with `asset_basis()` and adjusts `Grip_Left` / `Grip_Right` from the visible hand slots.
- The runtime socket record lives at `local/attachment-profiles.json` and the model at `local/humanoids/roman_heavy_v2_smooth_grip.glb`. The profile declares 28 joints, imported bone names, hand morphs and sockets keyed by M3.5 ID. The socket rotation uses Godot YXZ Euler order with degrees. [M4.0 contract at the original commit](https://github.com/AntonioSCosta/Sentinel/blob/46fee9b4faee51299473ba4e98a7a1605024a2fd/experiments/godot-tribola/character_integration/README.md)
- `LegionaryVisual` advances the existing clip once and applies the per-instance `EquippedPose` layer. The layer restores its previous edits, solves the arms on the real socket transforms and keeps the lower-body animation. The full provenance and the relationship to the Three.js implementation are in [M4.1 recovery](M4.1-RECOVERY.md).
- `LegionaryPosture` shares the shield solver, separates relaxed and combat movement, and fits the right forearm and wrist to the existing Grip morph and the M3.5 gladius. See the [M4.1B posture diagnosis and implementation](M4.1B-POSTURE.md).
- `RomanPostureRefinement` releases the clavicles and steadies the running gaze. Its scutum presets scale about the existing hand attachment and calibrate the carry and guard targets. See the [M4.1C diagnosis and review](M4.1C-ROMAN-POSTURE.md).
- M4.1D releases the clavicles slightly further and samples the original right upper-arm swing before the equipped solve. The sampled phase drives the elbow and wrist through a downward carry arc in relaxed run and a shorter ready arc in combat run.
- M4.1E uses the M4.1D unarmed shoulder arc for the relaxed drawn run shown in the playtest. Chest lean and twist lead the shoulder, then elbow and wrist rotations carry the rigid gladius attachment. The scutum follows the original hip rise and counters the chest turn. The M4.1D wrist solve remains the presentation layer for the rest of the state machine.
- M4.1F rotates the right hand during the relaxed drawn run. A shorter inward blade diagonal follows the existing shoulder phase in forearm space. The grip uses the same rigid socket and morph, with a small roll around the blade axis to give the guard room by the thigh.
- The draft contains code and metadata. The meshes, PBR textures and animation files are staged from previously approved sources for the private executable.

## Verification and release

```text
godot --headless --path . --script res://character_integration/test_presenter.gd -- --require-local --report=<absolute-json-path>
godot --headless --path . --script res://character_integration/test_roman_posture.gd -- --report=<absolute-json-path>
godot --path . --scene res://character_integration/character_demo.tscn -- --capture=<absolute-capture-directory>
python character_integration/export_demo.py --godot <godot-console.exe> --template <windows_release_x86_64.exe> --output <SENTINEL-Tribola-Character-Demo-M4.1F.exe>
```

The tests compare the same gait cycles and sample the side carry, guard, attack, recovery, block and the switch between shield sizes against the actual Tribola road height. Use `--gladius-only` to compare M4.1E and M4.1F blade angles, wrist motion, clearances and poses at 95% shield scale. Limb intersections are estimated with capsules. Forward+ captures sample a full running cycle at 30 Hz from the front, three-quarter and right side. The export stages a temporary copy with the review scene as its startup scene.
