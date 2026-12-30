# R7-B Performance Benchmarks, Integration Plan, Limitations & Owner Decisions

## 1. Performance & Scalability Measurements (Section 15)

Measured headlessly in Godot `4.7.2.stable` via `tools/benchmark_world.gd` across four scaling tiers (chunk baking optimized with `BAKE_SUB = 4`, precomputed hillshade grid, `PackedByteArray` writes, and 16×16 km viewport-culled static chunks — reducing `beira_herminia_v1` static terrain bake from `3,006.5 ms` down to `105.0 ms`, a **28.6× speedup**):

| Tier | Grid | Sites | Moving Entities | Gen (ms) | Nav Init (ms) | Chunk Bake (ms) | Path Corner (ms) | Path p95 (ms) | Tick avg (ms) | R9-A Export (ms) | Static Mem (MB) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `micro_equiv_14x11` | 14×11 | 6 | 5 | 3.18 | 0.58 | 10.56 | 0.057 | 0.030 | 0.019 | 0.99 | 24.83 |
| **`beira_herminia_v1` (Recommended)** | **48×32** | **31** | **14** | **14.62** | **5.06** | **104.99** | **0.159** | **0.140** | **0.058** | **33.20** | **25.67** |
| `stress_96x64` (24 comm) | 96×64 | 29 | 20 | 31.49 | 19.48 | 413.19 | 0.565 | 0.775 | 0.108 | 376.50 | 26.87 |
| `stress_160x104` (40 comm) | 160×104 | 47 | 32 | 82.99 | 52.90 | 1,128.41 | 1.040 | 2.259 | 0.189 | 2,472.66 | 29.82 |

### Key Takeaways
- **`beira_herminia_v1` (48×32 km, 12 communities, 31 sites, 14 moving entities)** loads + builds navigation + bakes all 6 static 16×16 chunks in **~125 ms total**, computes corner-to-corner A* in **0.16 ms**, runs entity simulation at **0.058 ms/tick** (well under the 2.0 ms production budget), and adds only **+0.84 MB** static memory over the 14×11 valley.
- **Scalability limit identified:** `R9AWorldContract.export_snapshot()` computes a full $O(N^2)$ all-pairs A* travel matrix. At 12 communities (`132` pairs) this is instantaneous (`33.2 ms`, cached once per open-path change). At 40 communities (`1,560` pairs on 160×104) it rises to `2,472 ms`. If future regions exceed ~20 communities, switch `settlement_travel_matrix` to a sparse k-nearest-neighbour graph or lazy per-pair cache.
- **Static map efficiency:** Static terrain chunks are baked once and frustum-culled in `MapCanvas._draw()`, so off-screen static terrain incurs zero per-frame work.

## 2. Automated Validation Results (Section 18)

All tests were executed automatically in Godot `4.7.2.stable` (not human playtesting):

| Suite | Command | Result |
| --- | --- | --- |
| R7-A vertical slice | `godot --headless --path experiments/godot-sentinel-world-r7 -s res://tests/run_r7a_tests.gd` | **35 passed, 0 failed** |
| R7-B world foundation | `godot --headless --path experiments/godot-sentinel-world-r7 -s res://tests/run_r7b_tests.gd` | **51 passed, 0 failed** |
| Live R6B production compatibility | `export_r6b_overlay.gd` + `godot --headless --path experiments/godot-sentinel-2d -s .../verify_production_r6b_compat.gd` | **23 passed, 0 failed** |
| Windowed OpenGL journey (R7-A) | `xvfb-run ... -s res://tools/capture_r7a_journey.gd` | **4 screenshots (1600×900)** |
| Windowed OpenGL journey (R7-B) | `xvfb-run ... -s res://tools/capture_r7b_journey.gd` | **6 screenshots (1600×900)** |

## 3. Production Integration Plan (Respecting Parallel Work)

Because Claude Code is actively developing **R8-A.3** (prologue) and **R9-A** (regional resistance & political systems), and Codex/ChatGPT handle **R6C** (equipment artwork & presentation), R7-B intentionally stops at an **isolated integration foundation** inside `experiments/godot-sentinel-world-r7/` with zero edits to `experiments/godot-sentinel-2d/` or `experiments/godot-sentinel-prologue/`.

### Exact Future Production Changes (Post-Review & Post-R9-A Coordination)

1. **Copy pure foundation modules into `experiments/godot-sentinel-2d/scripts/campaign/world/`:**
   - `world_rng.gd`, `world_definition.gd`, `world_blueprint_loader.gd`, `world_navigator.gd`, `world_validator.gd`, `campaign_adapter.gd`, `battlefield_geography_bridge.gd`, `r9a_world_contract.gd`, `save_migration_advisor.gd`.
2. **Add external data files into `experiments/godot-sentinel-2d/data/worlds/`:**
   - `beira_herminia_v1.blueprint.json`, `settlements_catalogue.json`, `exploration_catalogue.json`.
3. **Add `SimContext.expanded_region(world_id := "beira_herminia_v1", seed := 147)` in `sim_context.gd`:**
   - Keep `SimContext.micro_valley()` (`micro04`) 100% intact for existing saves and existing tests.
   - Use `CampaignAdapter.build_r6b_overlay_bundle()` to hydrate `Region`, `market`, `settlement_identity`, `settlement_profiles`, `forts`, `patrols`, `convoys`, and `exploration`.
4. **Update `save_game.gd` loader routing:**
   - Consult `SaveMigrationAdvisor.inspect_save_header()` before selecting `SimContext.micro_valley()` vs `SimContext.expanded_region()`.
5. **Generalize 4 small `micro04` site-ID assumptions (in coordination with R9-A):**
   - `outlaws.gd:79`: replace hardcoded `"vau"` reachability anchor with `ctx.region.company_start`.
   - `rome.gd:92`: replace hardcoded `War.sworn(state, "vau")` ford-closing check with crossing metadata `crossing.controllable_by`.
   - `world_gen.gd:113`: support per-convoy `from` depot ID (e.g., `depot_west` / `depot_south`) instead of single `"depot"`.
   - `war.gd`: keep Two Crossings 3-village autumn war scoped to `micro04`, letting Claude Code's R9-A drive regional resistance across all 12 communities on `beira_herminia_v1`.
6. **Optional visual upgrades to `map_view.gd`:**
   - Port the smooth Catmull-Rom river/road spline pass and subregion cartographic labels without altering `GoodsLook`, `TradePanel`, `CompanyPanel`, or R6C item/merchant sprite hooks.

## 4. Known Limitations

1. **Isolated prototype runtime:** `experiments/godot-sentinel-world-r7` runs a lightweight `AmbientWorldSim` for map visualization rather than embedding full R6B trade/battle UI panels (full R6B live execution is verified via `tools/verify_production_r6b_compat.gd` against unmodified `experiments/godot-sentinel-2d`).
2. **POI effects not yet wired into production `Locations` / `Hunting` / `Works`:** The 14 POIs carry structured `effects` dictionaries (`hunting_bonus`, `yield_mult`, `sight_bonus_km`, `merchant_waystation`, `unlocks_hidden_path`), but production `hunting.gd` and `works.gd` currently read terrain cells only and will need small additive hooks during production integration.
3. **Battlefield contract gaps:** 5 geography-to-battlefield nuances (`river_flank_contract`, `castro_defence_contract`, `elevation_slope_contract`, `hidden_path_battlefield_contract`, `biome_palette_contract`) are documented in `docs/R7B-CAMPAIGN-TO-BATTLE-GEOGRAPHY.md` and left unimplemented per Section 12/20 boundaries.
4. **No human playtesting:** All visual captures and journeys are automated test runs under Xvfb OpenGL; human pacing and readability feedback on the 48×32 scale is still needed.

## 5. Decisions Requiring Owner Approval

1. **Confirm 48×32 km (`beira_herminia_v1`, 12 communities) as the first expanded production region** (versus keeping 14×11 or scaling larger).
2. **Confirm save-compatibility policy (Option C):** Preserve legacy `micro04` saves untouched on the 14×11 valley, and launch **new campaigns** on `beira_herminia_v1` with explicit `world_id` + `world_version`.
3. **Confirm historical naming & provenance balance:** 1 securely attested site (`Igaedis`), 3 ancient disputed sites (`Lancia Oppidana`, `Erisana`, `Oxthraca`), and 9 fictional settlements preserving `Vau`, `Ribeira`, and `Penedo`.
4. **Approve R9-A handoff contract (`R9AWorldContract` v1)** with Claude Code before wiring `SimContext.expanded_region()` into `experiments/godot-sentinel-2d/`.
5. **Prioritize which of the 5 missing battlefield geography contracts** (e.g., `castro_defence_contract` or `river_flank_contract`) should be scheduled after R9-A.

## 6. Local Launch Instructions

```sh
# Interactive R7-B expanded map prototype (Linux / macOS)
./experiments/godot-sentinel-world-r7/play.sh

# Interactive R7-B expanded map prototype (Windows)
experiments\godot-sentinel-world-r7\Play-World-R7.bat

# Automated test suites (headless)
godot --headless --path experiments/godot-sentinel-world-r7 -s res://tests/run_r7a_tests.gd
godot --headless --path experiments/godot-sentinel-world-r7 -s res://tests/run_r7b_tests.gd

# Live compatibility verification against unmodified R6B production campaign
godot --headless --path experiments/godot-sentinel-world-r7 -s res://tools/export_r6b_overlay.gd
godot --headless --path experiments/godot-sentinel-2d -s ../godot-sentinel-world-r7/tools/verify_production_r6b_compat.gd

# Performance & scalability benchmarks
godot --headless --path experiments/godot-sentinel-world-r7 -s res://tools/benchmark_world.gd

# Automated windowed screenshot journey (Linux with Xvfb)
xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --audio-driver Dummy --path experiments/godot-sentinel-world-r7 -s res://tools/capture_r7b_journey.gd
```
