# SENTINEL 2D V0.2 — integration of the tactical prototype and the "O Vau" art

Branch `integration/sentinel-2d-v02`, cut from `prototype/sentinel-2d-tactics` (`baa37c3`, Antigravity) with the art of
`art/vau-2d-interactive` (`405edcd`, Astra). Both source branches, `main` and the 3D game are untouched.

**Play:** `Play-Sentinel-2D-V0.2.bat` (copy on the Desktop: `SENTINEL-2D-V0.2.bat`), or open `project.godot` in Godot 4.7.2.

| Key | |
|---|---|
| F6 | atmosphere: day / rain / night |
| F7 | soldier sprites 32 px / 24 px (32 px is the preferred direction; the sim is unchanged either way) |
| everything else | the prototype's controls (F1 in game) |

## What is integrated

- **Characters** — modular 32/24 px figures: Viriato (with his falcata), Lusitanian swordsmen, spearmen and slingers,
  Roman legionaries and velites; four looks each, chosen by soldier id so a warrior keeps his face. Oxen and carts
  (the cart shows the load it still carries). The Astra sheets had no combat frames: `tools/vau_art/` now also draws
  a strike wind-up, a strike, and a fallen pose per figure (12 columns instead of 9). Regenerate with
  `npm --prefix tools/vau_art ci && npm --prefix tools/vau_art run build`.
- **Terrain and obstacles are drawn from the simulation's own tiles** (`scripts/world/map_renderer.gd`): the river is
  the water mask (the drawn water always lies inside blocked tiles), the cliff walls are the blocked `CLIFF_FACE`
  bands, huts and boulders sit on their blocked footprints, the ford and the footbridge are the `FORD`/`BRIDGE` tiles,
  stairs are the `STAIRS` tiles. Soldiers and scenery share one y-sorted layer, so trunks, huts and walls pass in
  front of and behind them; tree crowns fade over soldiers standing beneath them.
- **Atmosphere** — Astra's grade shader (day/rain/night, cloud shadows), rain, river glitter, hamlet fire and smoke,
  lit windows at night, pollen. Presentation only.
- **Tactics kept as Antigravity wrote them** — selection, formations, orders, G4 traps (drawn from the same pack),
  combat, provision capture, withdrawal. `battle_sim_2d.gd` gained only a benchmark `roster` (25/75/150); at the default
  75 the simulation is identical (same state hash with and without the renderers; 31/31 original tests pass).
- **Encounter port (draft)** — `scripts/encounter/encounter_port.gd` reads a request and writes a result in the
  vocabulary *proposed* in `docs/architecture/m3-campanha-batalha-tatica.md`. It is a provisional adapter, not the
  contract: unsupported fields (`groups`, `site`, `cargo`…) are reported back, never guessed.

## Validation

```
godot --headless --path . --script res://tools/test_sentinel_2d.gd      # 31 / 31 (unchanged prototype suite)
godot --headless --path . --script res://tools/test_integration_2d.gd   # 26 / 26 (art, sprites<->units, obstacles, port)
godot --headless --path . --script res://tools/perf_sim.gd              # simulation alone
godot --path . -s res://tools/perf_2d.gd                                # real fight, rendered (GTX 1060)
```

Frame times on the GTX 1060 6GB (vsync off, whole map in view, real fight, `docs/v02/`):

| People | 24 px | 32 px | Simulation alone (per 1/60 s step) |
|---|---|---|---|
| 25 | 5.4 ms · 184 fps | 5.4 ms · 184 fps | 0.8 ms |
| 75 (the game) | 10.5 ms · 95 fps (p95 17.9) | 10.4 ms · 96 fps (p95 19.2) | 4.5 ms (p95 9.0) |
| 150 | 80 ms · 12 fps | 79 ms · 13 fps | **13.9 ms (p95 27.9)** |

150 people is not a rendering limit: the simulation alone costs 13.9 ms per step (it does not fit a 16.7 ms step at
p95), and the frame loop then runs several steps per frame. Rain and night cost nothing measurable
at 75–150. The standalone Astra demo (no combat, choreographed) runs 91–148 fps in every configuration
(`docs/v02/perf-astra-standalone.txt`), so the art itself is not the cost.
The simulation was not optimised: combat belongs to Antigravity.

## Known limits

- Dense Roman columns look crowded at 32 px: unit spacing is the simulation's (tuned for 24 px sprites). F7 helps.
- Trees do not block movement (as in the prototype: forests are cover, not walls), so a soldier can walk through a
  trunk; the y-sort hides most of it. Changing that would change pathing, i.e. balance.
- Attack frames are triggered when the simulation lands a blow (there is no wind-up in the sim), so the wind-up
  frame shows for ~50 ms after contact, then the extended frame.
- No dedicated hit or block frames: hits tint the sprite.
- Approval of the 32 px look is pending the player's playtest.
