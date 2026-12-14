# Large Battle Performance Optimizations — Integration Guide for Claude Terminal

Branch: `perf/sentinel-2d-large-battles` (branched cleanly from `22c5597` — **zero art, campaign, or HUD changes**).

---

## 1. Root Cause Profiling (BEFORE on NVIDIA GeForce GTX 1060 6GB)

Profiling real active battles across 25, 75, 150, and 300 soldiers identified four compounding bottlenecks:

1. **O(N²) Separation (`Formation2D.separation_force`) — 54% of sim at 150 soldiers (`16.29 ms/step`), 63% at 300 (`58.39 ms/step`).**
2. **O(N²) Enemy Targeting + `alive_members()` Array Allocations (`_nearest_enemy_soldier`) — 21% of sim at 150 (`6.34 ms/step`), 20% at 300 (`18.45 ms/step`).**
3. **Per-Tick Redundant Navigation & Group Probes (`clear_line`, Dictionary-based A*, `corridor_width_at`, `hold` slot recomputation, uncached `centroid()`) — ~22% of sim (`6.7 ms/step` at 150).**
4. **Fixed-Step Accumulator Death Spiral (`steps < 8`) + Per-Frame Dictionary Allocation in `_draw_actors()`:** When a 150-soldier sim step exceeded `16.67 ms`, `main.gd` executed `2–3` sim steps per frame (`67–97 ms/frame` → **17.3 FPS**).

---

## 2. Measured BEFORE vs AFTER Results (NVIDIA GeForce GTX 1060 6GB, Forward+ 1600×900)

| Soldiers | BEFORE Sim (`p50 / p95 / p99`) | AFTER Sim (`p50 / p95 / p99`) | BEFORE GTX 1060 (`FPS · p50 / p95`) | AFTER GTX 1060 (`FPS · p50 / p95`) | Speedup |
|---:|---|---|---|---|---|
| **25** | `1.68 / 2.50 / 2.98 ms` | **`0.91 / 1.53 / 1.75 ms`** | `260.8 FPS` (`3.48 / 6.24 ms`) | **`321.2 FPS`** (`2.92 / 4.88 ms`) | **1.23× FPS** (`1.8×` sim) |
| **75** | `8.90 / 12.90 / 13.92 ms` | **`2.65 / 3.58 / 4.16 ms`** | `86.8 FPS` (`9.14 / 23.59 ms`) | **`223.4 FPS`** (`3.95 / 7.51 ms`) | **2.57× FPS** (`3.4×` sim) |
| **150** | `27.06 / 48.04 / 56.67 ms` | **`6.37 / 9.55 / 10.62 ms`** | `17.3 FPS` (`67.74 / 97.07 ms`) | **`115.0 FPS`** (`6.71 / 16.94 ms`) | **6.65× FPS** (`4.5×` sim) |
| **300** | `86.76 / 118.91 / 125.05 ms` | **`12.90 / 18.59 / 21.04 ms`** | `5.3 FPS` (`241.89 / 367.75 ms`) | **`77.3 FPS`** (`7.67 / 25.25 ms`) | **14.58× FPS** (`6.8×` sim) |

- **150-soldier hotspot breakdown (BEFORE → AFTER):**
  - `separation`: `16.294 ms` → **`1.822 ms`** (`8.9×` faster)
  - `targeting`: `6.340 ms` → **`1.168 ms`** (`5.4×` faster)
  - `step_groups` total: `7.659 ms` → **`2.175 ms`** (`3.5×` faster)
  - `step_soldiers` total: `21.664 ms` → **`3.844 ms`** (`5.6×` faster)
  - `steps_per_frame` @ 150 soldiers: `1.88 (max 3)` → **`0.38 (max 1)`** (spiral eliminated!)

Raw JSON datasets: `docs/bench_before.json` and `docs/bench_after.json`.

---

## 3. Clean Commits to Cherry-Pick / Merge into V0.2

All changes live strictly inside `experiments/godot-sentinel-2d/`:

1. **`perf(sim): replace O(N^2) proximity scans with deterministic SpatialGrid2D`**
   - Adds `scripts/sim/spatial_grid_2d.gd` (`PackedInt32Array` intrusive linked-list grid, backwards insertion for strict ascending index determinism, zero allocations).
   - Adds `Formation2D.separation_force_grid()` (preserving legacy `separation_force()` for compatibility).
   - Replaces O(N²) loops in `BattleSim2D` (`separation`, `_nearest_enemy_soldier`, `_update_morale_and_numbers`, `_romans_near`, `_lus_near`, cart proximity) and `MapRenderer2D.update_visuals_grid()`.
2. **`perf(nav+sim): flat-array A* with path cache, cached group state and staggered queries`**
   - Rewrites `Nav2D.find_path()` with pre-allocated `PackedFloat32Array` / `PackedInt32Array` + generation stamps + deterministic 256-entry FIFO tile-pair path cache + direct-array `clear_line()`.
   - Adds per-tick `Group2D.alive_cache` / `cached_centroid` (invalidated immediately on death/extraction), cached `corridor_width_at` & `hold` slots, loop-invariant `exp()` hoisting, and deterministic 4-tick staggered retargeting / `clear_line` (`(tick_count + s.id) & 3 == 0`).
3. **`perf(runtime+render): guard fixed-step spiral, 16px spatial cells and O(N) Y-sort`**
   - Tightens `SpatialGrid2D` to 16×16 px cells (exact map tile grid).
   - Guards `main.gd` accumulator (`max_steps = 2` at `1x`, `3` at `2x`, clamped `_sim_acc`) to prevent frame-time spirals.
   - Replaces `BattleRenderer2D._draw_actors()` Dictionary allocation + lambda sort with O(N) `PackedInt32Array` Y-bucket counting sort (100% art-agnostic — works identically with Astra's new modular sprites!).

---

## 4. Notes for Claude Terminal Integration with Astra Art & Campaign (V0.2)
- **If Astra's modular maps change map dimensions (`W_PX`, `H_PX`):** Update `SpatialGrid2D` (`GRID_W = ceil(W_PX / 16)`, `GRID_H = ceil(H_PX / 16)`) or call a dynamic `resize(w_px, h_px)` helper on map load; likewise update `Nav2D.TOTAL_CELLS` and `BattleRenderer2D.Y_BUCKETS = ceil(H_PX / 4)` if map height changes.
- **If a map introduces dynamic obstacles mid-battle:** Call `nav.clear_cache()` when an obstacle opens/closes so cached tile-pair paths refresh immediately.
- **Art swap compatibility:** `BattleRenderer2D._draw_actors()` only sorts integer indices into `sim.units` / `sim.carts` / `sim.caches` / `sim.dropped_bundles`; replacing `_draw_soldier()` / `_draw_cart()` with Astra sprites retains the full O(N) zero-allocation sort automatically.
- **Verification commands after merging:**
  ```powershell
  & "Godot_v4.7.2-stable_win64_console.exe" --headless --path . --script res://tools/test_perf_regressions.gd
  & "Godot_v4.7.2-stable_win64_console.exe" --headless --path . --script res://tools/test_sentinel_v2.gd
  & "Godot_v4.7.2-stable_win64_console.exe" --path . --script res://tools/bench_large_battles.gd -- --label=V02_VERIFY
  ```
