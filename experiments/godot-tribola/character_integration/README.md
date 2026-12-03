# Tribola M4.0 character integration demo

Base commit `2e064a46277b1c2d5d2205637ff99cba180d723f` on `experiment/godot-tribola`. Owner Codex. The presentation, scene, assets catalog and tests live under `character_integration/`. The demo uses the existing Valley, Terrain, Water, Vegetation and Atmosphere builders. It creates two presentation nodes with no match or agent controller.

## Run from the checkout

Run these commands from `experiments/godot-tribola` with Godot 4.7.2 and Python 3.9 or later.

```text
python character_integration/stage_local.py --package <extracted-M3.5-directory> --lab <Character-Lab-V6-directory>
godot --headless --path . --editor --import
godot --path . --scene res://character_integration/character_demo.tscn
```

**Rest / Walk** alternates between idle playback and a walk along the valley road. **Camera** switches between three viewing angles. **Equipment** switches visibility of the sword and shield. **Tribola fallback** switches the review pair to the current troops using the original kit and animation library.

With the M3.5 assets staged, the two profiles are `roman_heavy_infantry` with scutum and gladius, and `lusitanian_swordsman` with caetra and falcata. Roman idle uses `Alert`. The Lusitanian uses the existing Posture V6 `Idle` for the preview and the unedited Smooth `Walking` for movement. Without the local assets, the original troops and kit make the scene usable. The game still launches `scenes/main.tscn` normally.

The five profiles are available to resolve from the catalog. Only the two demonstration loadouts have reference sockets. A profile with a missing model or any unresolved requested item uses the fallback. The reference swords can cross the body during motion and the original hands stay open. Final placement and grip validation belong to the handoff.

The public draft contains integration code and catalog metadata. The M3.5 runtime GLBs, Character Lab bodies and handoff files are staged in the ignored `local/` directory and included only in the local review build.

## Presentation contract

`Catalog` reads the approved M3.5 manifest and all five profiles. It resolves a profile using the current `(side, role, outfit)` keys. It caches the imported `PackedScene` per asset path, so instances share the meshes, materials and textures. `Presenter` owns instances, bone attachments, clip playback and slot visibility. `asset_basis()` is the conversion point for weapons with a +Y tip axis mounted in sockets defined along +Z. Shield transforms use their own socket data.

The two shipped preview rigs use reference sockets at the existing hand bone origins. These sockets permit visual review of the props and locomotion while final hand placement is pending. The presenter applies a grip weight of 1 for a hand with a visible mounted item, or 0 for an empty hand. The effect belongs to each mesh instance.

## Claude handoff

The latest Roman Grip GLB and measured `mixamo28_grip` profile were unavailable in the workspace, Downloads and the project refs checked for this delivery. The optional importer slot expects `local/humanoids/roman_heavy_v2_smooth_grip.glb` and `local/attachment-profiles.json` with a `profiles.mixamo28_grip` record.

- `joint_count` set to 28.
- `hand_bones` arrays of imported bone names for `left` and `right`.
- `hand_morphs` mapping those keys to `Grip_Left` and `Grip_Right`.
- `equipment` keyed by M3.5 ID, with each record's `hand`, optional bone override `bones`, `translation_m`, `rotation_deg_xyz` and the socket's `tip_axis`. Rotations use Godot's default Euler order with angles stored in degrees. Each local socket transform is composed with the asset orientation once.

The variant is selected ahead of ordinary Smooth when its model and profile load and the rig and morph names match. The published Claude V2 contract uses the original Tribola UAL rig. Its measurements apply to that rig. The new Lusitanian still needs its own approved hand and equipment calibration. [Claude's published attachment contract](https://github.com/AntonioSCosta/Sentinel/blob/be8dfc91f6ad36d7261e40cb3c8bc27e7d3888a3/art/soldiers-v2/INTEGRATION-CLAUDE.md)

## Tests and Windows export

```text
godot --headless --path . --script res://character_integration/test_presenter.gd -- --require-local
python character_integration/export_demo.py --godot <godot-console.exe> --template <windows_release_x86_64.exe> --output <SENTINEL-Tribola-Character-Demo-M4.exe>
```

The test checks the catalog, orientation conversion, independent hand weights against an in-memory mesh, sharing of real imported resources, the two presenters, movement on the terrain and switching to the legacy troops. Include `--require-local` when testing with the staged assets. The Windows export uses a temporary copy of the project and starts directly in the demo.
