# SENTINEL — Tactical Command Lab V1

Isolated tactical troop command prototype built on `experiment/godot-tribola` (`2e064a4`), on independent branch `prototype/tactical-command-v1`.

## Modules (`scripts/tactical/`)

- `tactical_types.gd` (`TacticalTypes`) — enums, labels, `CombatAdapter`, `CharacterVisualAdapter`
- `order_queue.gd` (`OrderQueue`) — active + FIFO queued order management
- `group_state.gd` (`GroupState`) — 5-fighter tactical group state, gait, orientation, crumbs
- `tactical_navigation.gd` (`TacticalNavigation`) — destination validation (`validate_destination`), A* pathing, corridor width probing, fallback rally search
- `formation_controller.gd` (`FormationController`) — 5-fighter formations (`LINE`, `WEDGE`, `COLUMN`), multi-group line layout, narrow-path adaptation, arrival reorganization, Viriato escort slots, anti-overlap steering
- `unit_selection.gd` (`UnitSelection`) — single, multi, marquee box, and deselect logic
- `tactical_input.gd` (`TacticalInput`) — tactical & 3rd-person input routing, drag-to-orient, Withdraw targeting
- `tactical_presentation.gd` (`TacticalPresentation`) — 3D ground previews/markers + understated HUD
- `tactical_unit.gd` (`TacticalUnit`) — terrain-grounded locomotion & `TroopsVisualAdapter`
- `tactical_command_lab.gd` (`TacticalCommandLab`) — fixed-step coordinator integrated with `GameShell`, `CameraRig`, `ThirdPerson`, and `Valley`/`Terrain`

## Running & Testing

```sh
# Headless automated validation (32 checks)
Godot_v4.7.2-stable_win64_console.exe --headless --path experiments/godot-tribola --script res://tools/test_tactical_lab.gd

# Windowed validation with screenshot capture (42 checks)
Godot_v4.7.2-stable_win64_console.exe --path experiments/godot-tribola --script res://tools/test_tactical_lab.gd -- --evidence=<abs_dir> --report=<abs_json>
```
