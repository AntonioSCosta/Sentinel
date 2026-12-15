# SENTINEL Hybrid Combat — Multi-Scenario & P3 Pacing Measurement Report

Branch: `experiment/sentinel-hybrid-multiscenario`
Base sources verified:
- `compat/tactical-toolkit-godot-2d` (`16564d5`)
- `experiment/sentinel-2d-hybrid-combat-v2` (`070cb95`)
- `feature/sentinel-world-expansion-v3` (`f1a5f00`)

## P1 & P2 — Multi-Scenario Compatibility Summary

- **`HybridEncounterAdapter`** (`scripts/hybrid/hybrid_encounter_adapter.gd`): loads any `sentinel.godot2d.scenario/1` JSON via `ScenarioMapLoader.apply(map, data)` into a canonical encounter dictionary (`hero`, `squads[]`, `romans[]`, optional `cart`, `objects[]`, `ambush_zones[]`, `exits[]`, `roman_exit`, `objectives[]`). Also generates the native **O Vau** encounter as pure data so O Vau runs through the exact same code path as a regression test.
- **`HybridSim.start_encounter(data, mode, seed)`** (`scripts/hybrid/hybrid_sim.gd`): removes all hardcoded O Vau tiles/rosters/objects/exits. Supports dynamic squad counts (`3` on O Vau, `5` on Mountain Pass), mixed roles per squad, multiple authored exits, and strict pre-spawn validation (`validate_encounter`).
- **No silent relocation:** `start_encounter()` validates every hero spawn, squad anchor, enemy spawn, trap/object point, ambush zone, and extraction exit against `map.passable()` and `map.reachable()`. Invalid coordinates fail loudly with explicit error logs and are never silently projected.
- **High-ground fix:** corrected `f.on_high_ground = (map.elevation_at(f.pos) >= 2)` (previously `>= 1`, which mistakenly marked the entire valley floor as high ground).
- **Mountain Pass authoring fix (explicit, audited):** 2 points in `data/scenarios/mountain-pass-ambush.json` sat on impassable terrain (`bears` on `CLIFF_FACE (34,14)` and `barricade.west-verge` on `CRAG (29,18)`). Both were moved 1 tile south onto adjacent walkable `GRASS` (`(34,15)` and `(29,19)`) with explicit `snapped_from` metadata matching Freebuff's `watch-road` convention. Recommended for upstream sync in `src/tactical/toolkit/godot2d-export.js`.
- **Visual regression prevention (P4):** preserves `070cb95` cleanly — zero circular shadows or discs underneath soldiers, props, or cart; zero permanent unit rings; restrained natural atmosphere grade; Astra's base art untouched.

## P3 — Combat Pacing Measurements (Before Any Major Rebalance)

Measured via `tools/measure_hybrid_pacing.gd` across **5 fixed seeds** (`147, 203, 311, 419, 527`) at `60 Hz` with **zero balance changes**:

| Scenario & Tactic (5-seed average) | Wins | Duration | 1st Kill | Lus Dead @10s / @19s / End | Rom Dead @10s / @19s / End | Rom Panicked | Block % | Flank % | Isolation Deaths | Avg Sim Step |
| --- | ---: | ---: | ---: | --- | --- | ---: | ---: | ---: | ---: | ---: |
| **Mountain Pass (24 vs 24) · Frontal** | 5/5 | `9.7s` | `0.5s` | `2.0 / 2.0 / 2.0` | `6.4 / 6.6 / 6.6` | `23.2 / 24` | `13.6%` | `40.3%` | `55.8%` | `5.13 ms` |
| **Mountain Pass (24 vs 24) · Defensive Line** | 5/5 | `13.3s` | `2.5s` | `6.8 / 8.2 / 8.2` | `2.0 / 3.2 / 3.2` | `23.2 / 24` | `10.3%` | `44.3%` | `43.9%` | `4.50 ms` |
| **Mountain Pass (24 vs 24) · Ambush + Trap + Withdraw** | 5/5 | `9.5s` | `2.5s` | `4.4 / 4.4 / 4.4` | `3.4 / 4.0 / 4.0` | `22.8 / 24` | `10.3%` | `47.9%` | `26.2%` | `5.35 ms` |
| **O Vau (13 vs 20) · Frontal** | 5/5 | `12.1s` | `4.3s` | `1.2 / 1.4 / 1.4` | `5.4 / 6.2 / 6.2` | `13.4 / 20` | `8.5%` | `50.8%` | `36.8%` | `3.90 ms` |
| **O Vau (13 vs 20) · Defensive Line** | 5/5 | `18.3s` | `2.9s` | `2.4 / 2.4 / 2.4` | `3.8 / 3.8 / 3.8` | `15.4 / 20` | `10.9%` | `51.1%` | `19.4%` | `3.88 ms` |

### Key Findings (Why Combat Resolves Too Fast Without Touching HP)

1. **Runaway Morale Domino Cascade (Primary driver of 9–13s endings):**
   On Mountain Pass, `23.2 / 24` Romans panic after only `3.2–6.6` actual kills! Four stacked morale drains compound in under 3 seconds:
   - Per-hit morale drain (`-dmg * 0.18` individual + `-dmg * 0.086` squad) + flank morale shock (`-12` to `-18`).
   - Officer death hits **every** Roman squad across the entire map (`-32` squad / `-22` individual). Because Mountain Pass has **2 officers**, killing both inflicts `-64` squad / `-44` individual morale globally.
   - Individual panic emits `-9` contagion within `88 px`, flipping `panicked * 2 >= n`, which triggers squad rout (`-18` to all squads within `150 px`) — collapsing the entire Roman column in a single chain reaction.
2. **Inflated Flank Crit Frequency (`40.3% – 51.1%` of all melee blows):**
   Almost half of all hits score as `1.38x` flank crits (`dot < 0.25`) + `0.28s` stagger + `-12` morale because lateral duel strafing and smoothed `lerp_angle` turning rotate fighters slightly off-axis during frontal duels.
3. **Weak Defensive Behaviour & Formation Support (`8.5% – 13.6%` block rate):**
   Shield-bearing soldiers in `LINE` formation receive **no block-chance or morale-cohesion bonus** from adjacent squadmates. A defensive Roman maniple or Lusitanian shield wall only blocks ~1 in 10 blows.
4. **No AI Stamina / Fatigue Cadence:**
   Only Viriato spends stamina. AI fighters swing nonstop at fixed `0.92s–1.12s` intervals without fatigue slowdowns or guard-recovery pauses, compressing melee attrition into ~10 seconds.
5. **High Isolation Lethality (`43.9% – 55.8%` of deaths in open clashes) & Immediate Contact Spawn:**
   On Mountain Pass, `slingers` (`744, 352`) spawn ~`40 px` from `Rearguard Maniple` (`716, 322`), causing `1stKill = 0.1s` in frontal runs before the player can issue a single order.

### Recommended Structural Rebalance (Awaiting Approval — Not Yet Applied)
Rather than multiplying HP, the data points cleanly to 5 targeted structural levers:
1. **Formation shield-wall & defensive stance bonuses:** `LINE` formation and `defend` orders grant `+25%` frontal block chance and `+35%` morale cohesion while allies are within `36 px` (raising frontal block rates from ~10% to ~35–45% so lines actually lock and grind!).
2. **True rear/flank geometry:** narrow flank-crit threshold from `dot < 0.25` (75 deg) to `dot < -0.15` (true side/rear > 98 deg) so frontal strafe duels stop triggering accidental crits.
3. **AI stamina & combat cadence:** give AI fighters stamina expenditure on swings/blocks/sprints so sustained melees naturally breathe into bursts + guard-recovery pauses (stretching engagements from ~11s to ~35–55s organically).
4. **Bounded morale shocks & officer radius:** cap officer-death shock to `160 px` radius (not map-wide), reduce per-hit morale bleed, and add a `2.5s` contagion cooldown so Roman discipline cracks visibly without collapsing all 4 cohorts in 1 second.
5. **Safe initial contact distance:** audit Mountain Pass `slingers` vs `Rearguard Maniple` initial distance so players always have a clean opening window to position or ambush.

## Validation Summary
- `tools/test_scenario_import.gd`: **28/28 passed** (`2 of 2` prep anchors accepted).
- `tools/test_hybrid_combat.gd`: **33/33 passed** (O Vau regression, strict validation negative test, high-ground `elev >= 2` verification, full Mountain Pass functional suite).
- Visual inspection on GTX 1060 (`6` captures across Mountain Pass & O Vau): confirmed clean natural terrain, zero dark circular shadows/discs under soldiers, crisp 5-squad dynamic HUD, and preserved Astra art.
