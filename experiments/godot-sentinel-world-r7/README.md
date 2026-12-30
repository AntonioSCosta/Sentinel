# SENTINEL — Expanded World Prototype, Foundation & Visual Overhaul (R7-A / R7-B / R7-B.1)

Isolated Godot 4.7 (`gl_compatibility`) world-expansion prototype, reusable geographical integration foundation, and R7-B.1 historical visual overhaul for SENTINEL. Leaves `experiments/godot-sentinel-2d/` (production campaign) and `experiments/godot-sentinel-prologue/` (Claude Code's R8-A.3 prologue) untouched.

## Structure

- `assets/reused/` — Curated read-only copies of approved SENTINEL sprites, 9-patch UI frame, and Cinzel/EB Garamond fonts (see [`R7B1-ASSET-CATALOGUE-PROVENANCE.md`](docs/R7B1-ASSET-CATALOGUE-PROVENANCE.md))
- `data/worlds/` — Reusable JSON world blueprints (`beira_herminia_v1.blueprint.json`, `micro_equiv_14x11.blueprint.json`)
- `data/settlements_catalogue.json` — 12 geographically & economically distinct communities with historical provenance (`attested`, `disputed`, `fictional`)
- `data/exploration_catalogue.json` — 14 meaningful exploration locations covering every Section 9 category
- `data/strings.json` — English (`en`) and European Portuguese (`pt-PT`) UI catalogue
- `scripts/foundation/` — Pure rendering-independent world data layer (`WorldDefinition`, `WorldBlueprintLoader`, `WorldNavigator`, `WorldValidator`, `AmbientWorldSim`)
- `scripts/integration/` — Production compatibility & coordination contracts (`CampaignAdapter`, `BattlefieldGeographyBridge`, `R9AWorldContract`, `SaveMigrationAdvisor`)
- `scripts/view/` — R7-B.1 layered historical 2D presentation (`WorldAssets`, `WorldLandscapeTrace`, `TerrainChunkPainter`, `LandmarksLayer`, `world_atmosphere.gdshader`, `MapCanvas`, `WorldCamera`)
- `tests/` — Headless regression suites (`run_r7a_tests.gd`, `run_r7b_tests.gd`, `run_r7b1_visual_tests.gd`)
- `tools/` — Live R6B compatibility harness (`export_r6b_overlay.gd`, `verify_production_r6b_compat.gd`), scalability benchmarks (`benchmark_world.gd`), before/after visual capture (`capture_before_after.gd`), and camera tour recorder (`record_camera_tour.gd`)
- `docs/` — Complete engineering & visual documentation:
  - [`R7A-PROTOTYPE-STATUS.md`](docs/R7A-PROTOTYPE-STATUS.md)
  - [`R7B-BASELINE-AUDIT.md`](docs/R7B-BASELINE-AUDIT.md)
  - [`R7B-WORLD-ARCHITECTURE.md`](docs/R7B-WORLD-ARCHITECTURE.md)
  - [`R7B-CAMPAIGN-TO-BATTLE-GEOGRAPHY.md`](docs/R7B-CAMPAIGN-TO-BATTLE-GEOGRAPHY.md)
  - [`R9A-COORDINATION-CONTRACT.md`](docs/R9A-COORDINATION-CONTRACT.md)
  - [`R7B-SAVE-COMPATIBILITY.md`](docs/R7B-SAVE-COMPATIBILITY.md)
  - [`R7B-INTEGRATION-PLAN.md`](docs/R7B-INTEGRATION-PLAN.md)
  - [`R7B1-ASSET-CATALOGUE-PROVENANCE.md`](docs/R7B1-ASSET-CATALOGUE-PROVENANCE.md)
  - [`R7B1-RENDERING-ARCHITECTURE.md`](docs/R7B1-RENDERING-ARCHITECTURE.md)
  - [`r7b1-evidence/`](docs/r7b1-evidence/) — 12 before/after comparison pairs, night/rain showcases, metrics, and animated camera/travel tour

## Quick Start & Controls

```sh
# Launch interactive prototype (Linux / macOS)
./experiments/godot-sentinel-world-r7/play.sh

# Launch interactive prototype (Windows)
experiments\godot-sentinel-world-r7\Play-World-R7.bat

# Run all automated tests (R7-A + R7-B + R7-B.1 Visual + Live R6B Compat)
godot --headless --path experiments/godot-sentinel-world-r7 -s res://tests/run_r7a_tests.gd
godot --headless --path experiments/godot-sentinel-world-r7 -s res://tests/run_r7b_tests.gd
godot --headless --path experiments/godot-sentinel-world-r7 -s res://tests/run_r7b1_visual_tests.gd
godot --headless --path experiments/godot-sentinel-world-r7 -s res://tools/export_r6b_overlay.gd
godot --headless --path experiments/godot-sentinel-2d -s "$PWD/experiments/godot-sentinel-world-r7/tools/verify_production_r6b_compat.gd"
```

**Interactive Controls:**
- **Left-click terrain:** March Viriato's company along the previewed route
- **Left-click site:** Inspect settlement, Roman camp, or exploration POI card
- **WASD / Arrows / Right-or-Middle drag:** Pan camera across Terras do Hermínio
- **Mouse wheel / `+` `-`:** Smooth zoom between regional overview and local view
- **`Space` / `1` `2` `3`:** Pause / 1× / 2× / 4× campaign time
- **`C`:** Center on Viriato's company
- **`M`:** Cycle visual-only atmosphere mood (`Auto`, `Day`, `Dusk`, `Night`, `Rain`)
- **`F`:** Toggle `[Debug] Fog` / `[Debug] Atlas`
