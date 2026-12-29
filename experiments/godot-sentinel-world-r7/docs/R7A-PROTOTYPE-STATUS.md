# R7-A World Expansion Prototype — Status, Scale Findings & Limitations

## 1. Repository Verification

Before starting R7-A/R7-B work, the repository was inspected against `origin/develop`:

- **Verified `develop` SHA:** `7b64ada7d328236fb04bff054222fafa221cee75` (Merge PR #89 `feat/r6b-trade-construction`).
- **Prior R7-A branch status:** `prototype/r7a-world-expansion` did not exist on `origin`, `experiments/godot-sentinel-world-r7/` did not exist on `develop`, and no R7-A pull request existed.
- **Parallel work verified:** Draft PR #90 (`prototype/r8a-galba-prologue` → `develop`) is isolated to `experiments/godot-sentinel-prologue/`. Production campaign (`experiments/godot-sentinel-2d/`) passes all baseline suites (`96/96` campaign tests, `110/110` R6B trade checks, `48/48` integrity checks).

Per execution order, this branch (`prototype/r7a-world-expansion`) delivers and validates the navigable R7-A vertical slice first, keeping R7-A and R7-B scopes strictly separated.

## 2. Scale & Architecture Evaluation

Comparing existing scales in the repository:

| World | Dimensions | Cells (1 km²) | Communities | Measured Assessment |
| --- | --- | --- | --- | --- |
| Active `micro.json` (R2–R6B) | 14×11 km | 154 | 3 | Tight trading/war loop, zero dead time, but too cramped for exploration, biome variety, or regional resistance. |
| Legacy V3 (`region.json` v2) | 80×52 km | 4,160 | 8 | Better scope, but explorer journeys produced 44 h quiet stretches. |
| Legacy R2-H (`region.json` v4) | 280×256 km | 71,680 | 24 | Excessively large and sparse; long empty marches and heavy grid footprint. |
| **R7-A Prototype (`beira_herminia_r7a`)** | **48×32 km** | **1,536** | **12** | **Sweet spot:** ~10× the active valley's area, 12 communities within the 8–15 target, 2.5–5 h between neighbouring communities, 14–20 h cross-region campaigns. |

## 3. Delivered R7-A Navigable Vertical Slice

Located in `experiments/godot-sentinel-world-r7/`:

- **Hybrid deterministic geography (`scripts/world/world_prototype_data.gd`):** 48×32 km *Terras do Hermínio* combining stable major landmarks (Hermínio mountain range, Rio Zêzere, Ribeira do Ponsul, 4 open crossings + 2 hidden mountain/river crossings, Roman Via + regional tracks, 12 communities, 3 Roman camps + depot, 6 initial exploration POIs) with seeded procedural minor terrain variation (`scripts/world/world_rng.gd`).
- **Terrain-weighted A* pathfinding (`scripts/world/world_pathfinder.gd`):** Distinct Lusitanian vs Roman traversal weights, dynamic closed-ford detours, hidden-path shortcuts (`Souto → Lancia` drops from `13.3 h` to `9.2 h`, never used by Rome), and route previews (distance km, estimated hours, rations, crossings).
- **Navigable camera & cartographic map (`scripts/view/world_camera.gd`, `scripts/view/map_canvas.gd`):** WASD/arrow/drag pan, scroll & `+/-` zoom, strict boundary clamping, pre-baked topographic relief texture, fog-of-war discovery, hover route preview, click-to-march, `Pause/1x/2x/4x` speed selector, and bilingual English / European Portuguese (`pt-PT`) HUD (`data/strings.json`).
- **Validation:** `tests/run_r7a_tests.gd` (`35/35` passing headless checks) and automated windowed journey captures (`tools/capture_r7a_journey.gd` → `docs/r7a-evidence/`).

## 4. Documented Limitations (Addressed in R7-B)

1. **Hardcoded prototype blueprint:** Geography and site definitions live in GDScript (`world_prototype_data.gd`) rather than external reusable JSON blueprints and catalogues.
2. **Stair-stepped visual cartography:** Rivers, tracks, and woodland edges follow 1 km grid steps, and mountain/tree markers redraw per cell each frame rather than using spline geometry and cached static chunks.
3. **Partial POI variety & no live ambient entities:** Only 6 POIs are present (missing several Section 9 exploration categories) and no merchants, patrols, convoys, or bandits yet move on the prototype map.
4. **No production compatibility harness or R9-A contract yet:** Campaign adapters (`Region`, R6B `Trade`/`Hunting`/`Works`/`Garrison`, battlefield geography, save migration, and the headless R9-A political data contract) are intentionally deferred to the R7-B branch (`feat/r7b-world-foundation`).

## 5. Local Launch

```sh
# Linux / macOS
./experiments/godot-sentinel-world-r7/play.sh

# Windows
experiments\godot-sentinel-world-r7\Play-World-R7.bat

# Headless tests
godot --headless --path experiments/godot-sentinel-world-r7 -s res://tests/run_r7a_tests.gd
```
