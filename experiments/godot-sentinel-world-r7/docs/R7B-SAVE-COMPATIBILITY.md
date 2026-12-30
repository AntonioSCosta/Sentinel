# R7-B Save Compatibility & Migration Recommendation

## 1. Current Save Format (Audited on `develop`)

In `experiments/godot-sentinel-2d/scripts/campaign/sim/save_game.gd`:
- Format: `"sentinel.world.save"`, `VERSION = 4` (oldest supported: `1`).
- Stores both readable `state` JSON and exact base64 binary copy (`exact`) for bit-exact float determinism.
- Already guards scenario mismatches via `if state.get("scenario", "r2h") != ctx.scenario: return {"ok": false, "why": "scenario"}`.
- Active R2–R6B campaigns save with `state.scenario = "micro04"` on the 14×11 km valley (`micro.json`).
- Historical `WorldUpgrade.to_v3` / `to_v4` migrated 40×26 → 80×52 → 160×104 → 280×256 saves using anchor offsets (`region_v06_anchors.json`).

## 2. Comparison of Migration Strategies

| Option | Description | Pros | Risks / Drawbacks |
| --- | --- | --- | --- |
| **A. In-place automatic migration of `micro04` → `beira_herminia_v1`** | Remap `micro04` coordinates, explored bitstring, 3-village `state.war`, and merchants onto the western quarter of the 48×32 map on load. | Single world path; players continue existing runs on the larger map. | **High risk:** `state.war` (3-village autumn timer & Vetilius arrival) is balanced for 14×11 travel times; remapping invalidates in-flight paths, patrol routes, hunting ground keys (`3×3` grid indices), and breaks deterministic replay of existing R2–R6B test fixtures. |
| **B. Expanded world for new campaigns only (drop old saves)** | Replace `micro04` with `beira_herminia_v1` and reject older saves. | Minimal code. | **Unacceptable:** Silently or abruptly invalidates players' ongoing R6B campaigns and breaks compatibility with existing save fixtures. |
| **C. Explicit `world_id` + `world_version` routing (RECOMMENDED)** | Stamp every new expanded campaign with explicit `world_id: "beira_herminia_v1"`, `world_version: 1`, `world_seed`. Keep existing `micro04` saves loading cleanly onto `SimContext.micro_valley()` untouched, and launch **new campaigns** on `beira_herminia_v1`. | **Safest option:** Zero silent migration, zero save invalidation, 100% deterministic replay of existing `micro04` / `r2h` saves & fixtures, cleanly extensible to future regions (`world_id` registry). | Maintains two lightweight world loaders (`micro04` legacy + `WorldBlueprintLoader`), both sharing the same `Region` / `WorldSim` engine. |

## 3. Recommended Save Envelope & Routing Contract

Implemented and tested in `scripts/integration/save_migration_advisor.gd` (`SaveMigrationAdvisor`):

```json
{
  "format": "sentinel.world.save",
  "version": 4,
  "state": {
    "scenario": "beira_herminia_v1",
    "world_id": "beira_herminia_v1",
    "world_version": 1,
    "world_seed": 147
  }
}
```

### Routing Rules
1. If `state.world_id` is present:
   - Load the matching registered blueprint (`beira_herminia_v1`, `world_version == 1`).
   - If `world_version > SUPPORTED_VERSION` or `world_id` is unknown: refuse cleanly with an explicit player-facing message (`newer_world_version` / `unknown_world_id`) — never overwrite or partially load.
2. If `state.world_id` is absent:
   - Route `scenario == "micro04"` to `SimContext.micro_valley()` untouched (`preserve_legacy_micro`).
   - Route absent / `"r2h"` to legacy `SimContext.load_from()` untouched (`preserve_legacy_r2h`).
3. Existing saves on disk are **never** modified unless the player explicitly saves in-game.
