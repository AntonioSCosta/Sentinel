# SENTINEL — Expanded World Prototype & Integration Foundation (R7-A / R7-B)

Isolated Godot 4.7 (`gl_compatibility`) world-expansion prototype and reusable geographical integration foundation for SENTINEL. Leaves `experiments/godot-sentinel-2d/` (production campaign) and `experiments/godot-sentinel-prologue/` (Claude Code's R8-A.3 prologue) untouched.

## Structure

- `data/worlds/` — Reusable JSON world blueprints (`beira_herminia_v1.blueprint.json`, `micro_equiv_14x11.blueprint.json`)
- `data/settlements_catalogue.json` — 12 geographically & economically distinct communities with historical provenance (`attested`, `disputed`, `fictional`)
- `data/exploration_catalogue.json` — 14 meaningful exploration locations covering every Section 9 category
- `data/strings.json` — English (`en`) and European Portuguese (`pt-PT`) UI catalogue
- `scripts/foundation/` — Pure rendering-independent world data layer (`WorldDefinition`, `WorldBlueprintLoader`, `WorldNavigator`, `WorldValidator`, `AmbientWorldSim`)
- `scripts/integration/` — Production compatibility & coordination contracts (`CampaignAdapter`, `BattlefieldGeographyBridge`, `R9AWorldContract`, `SaveMigrationAdvisor`)
- `scripts/view/` — Sombre historical cartographic renderer (`MapCanvas`, 16×16 km cached static chunks + smooth splines) and `WorldCamera`
- `tests/` — Headless test suites (`run_r7a_tests.gd`, `run_r7b_tests.gd`)
- `tools/` — Live R6B compatibility harness (`export_r6b_overlay.gd`, `verify_production_r6b_compat.gd`), scalability benchmarks (`benchmark_world.gd`), and automated windowed screenshot journeys (`capture_r7a_journey.gd`, `capture_r7b_journey.gd`)
- `docs/` — Complete engineering documentation:
  - [`R7A-PROTOTYPE-STATUS.md`](docs/R7A-PROTOTYPE-STATUS.md)
  - [`R7B-BASELINE-AUDIT.md`](docs/R7B-BASELINE-AUDIT.md)
  - [`R7B-WORLD-ARCHITECTURE.md`](docs/R7B-WORLD-ARCHITECTURE.md)
  - [`R7B-CAMPAIGN-TO-BATTLE-GEOGRAPHY.md`](docs/R7B-CAMPAIGN-TO-BATTLE-GEOGRAPHY.md)
  - [`R9A-COORDINATION-CONTRACT.md`](docs/R9A-COORDINATION-CONTRACT.md)
  - [`R7B-SAVE-COMPATIBILITY.md`](docs/R7B-SAVE-COMPATIBILITY.md)
  - [`R7B-INTEGRATION-PLAN.md`](docs/R7B-INTEGRATION-PLAN.md)

## Quick Start

```sh
# Launch interactive prototype (Linux / macOS)
./experiments/godot-sentinel-world-r7/play.sh

# Launch interactive prototype (Windows)
experiments\godot-sentinel-world-r7\Play-World-R7.bat

# Run automated tests
godot --headless --path experiments/godot-sentinel-world-r7 -s res://tests/run_r7a_tests.gd
godot --headless --path experiments/godot-sentinel-world-r7 -s res://tests/run_r7b_tests.gd
```
