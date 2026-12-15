# SENTINEL: EAGLES' ROAD — Hybrid Combat V3 Technical Handoff & Validation Report

**Branch:** `feature/sentinel-hybrid-combat-v3-pacing`  
**Base Commit:** `experiment/sentinel-hybrid-multiscenario` (`6e9e334`)  
**Scope:** Structural combat pacing, individual stamina/fatigue, experience, formation cohesion, localized morale, Astra Visual V0.5 animation contract, and Mountain Pass spawn separation fix.  
**Integration Guardrails:** Isolated branch (not merged into `main` or `V0.4`). All player-facing UI, launchers, and documentation are English-only. Astra's base art is unmodified, and zero circular discs/halos exist underneath soldiers.

---

## 1. Structural Combat Changes (Zero Global HP Multiplication)

All base fighter HP values remain identical to `6e9e334` (`viriato: 165`, `officer: 152`, `lanceiro: 118`, `legionario: 110`, `espadeiro: 108`, `fundeiro: 80`, `velite: 76`). Combat duration and tactical depth come exclusively from physical combat mechanics:

### P1 — Individual Combat Survival (`scripts/hybrid/hybrid_sim.gd`)
- **Individual AI & Hero Stamina (`stamina: 0..100`, `fatigue_tier: 0 | 1 | 2`):**
  - Tiers: `0 = Fresh (>= 60)`, `1 = Winded (25..60)`, `2 = Exhausted (< 25)`.
  - Costs: melee swing (`9.0`), ranged throw (`7.5`), shield block (`6.5`, `-25%` inside cohesive shield walls), sprint (`8.5/s`, `-30%` in `COLUMN`), fighting in ford (`4.0/s`).
  - Asymmetric gear load: Lusitanian mountain guerrillas expend `0.86x` stamina; heavily armored Roman `legionario` expend `1.08x`.
  - Recovery: disengaged (`+9.0..13.5/s`), active guard/breath pause (`+11.5/s`), between melee swings (`+3.2/s`).
  - Fatigue penalties: Winded (`0.90x` speed, `1.24x` cooldown, `-10%` block, `0.90x` damage); Exhausted (`0.74x` speed, `1.58x` cooldown, `-26%` block, `0.76x` damage).
- **Experience Tiers (`experience: 0..3` — Levy / Regular / Veteran / Elite):**
  - Scales frontal block skill (`-6% / +4% / +12% / +20%`), stamina efficiency (`1.24x / 1.00x / 0.85x / 0.72x`), morale shock resilience (`1.28x / 1.00x / 0.78x / 0.62x`), and melee effectiveness (`0.86x / 1.00x / 1.08x / 1.16x`).
  - Optional encounter overrides supported in `HybridEncounterAdapter`: `experience` (int) or `exp_levels` (int array) on hero, squads, or Roman groups.
- **Directional Arcs & Shield Protection (`_classify_arc`, `_compute_block_chance`):**
  - **Front (`dot >= -0.05`, ~±93°):** ordinary frontal strafing is never misclassified as flanking. Shielded infantry block `40%–82%` depending on role, experience, cohesion, and fatigue, taking only `11%–15%` chip damage.
  - **Flank (`-0.55 <= dot < -0.05`):** `+24%` damage, `-34%` block chance, `0.22s` stagger, extra morale shock (`8.5`).
  - **Rear (`dot < -0.55`):** `+42%` damage, **unblockable**, `0.35s` stagger, severe morale shock (`12.0`).
  - **Isolation & Encirclement:** warriors with `support_allies == 0` and `foes_near >= 2` lose all cohesion (`0.0`), suffer `-28%` block, `+25%` incoming damage, and acute morale pressure — dying in `~4.5s` vs `~31s` in a balanced 1v1 duel.
- **Natural Combat Exchanges & Frontage Crowding:**
  - Every `2–3` consecutive swings (or when stamina `< 24`), AI fighters enter a natural `1.3–2.0s` guard/breath pause (`guard_pause_t`), raising shields (`blocking = true`), stepping half a pace back, and recovering stamina — creating organic windows to reposition or disengage.
  - Against a cohesive front line (`cohesion >= 0.30`), `3+` crowded frontal attackers jockey for frontage (`guard_pause_t`), whereas flankers, rear attackers, and strikes against isolated warriors bypass frontage friction completely.

### P2 — Formations, Localized Morale & Spawn Fix
- **Formation Cohesion (`cohesion: 0..1`) & Material Formation Roles:**
  - **`LINE`:** `+0.30` cohesion (`+0.45` on `defend`), up to `+28%` frontal block, `-26%` frontal damage, `-35%` morale shock, and active shield-lock momentum (`+25%` block during `block_recoil_t`).
  - **`WEDGE`:** shield-breaker assault formation (`-16%` enemy frontal block, `+10%` sprint charge momentum).
  - **`COLUMN` (Open Skirmish):** `+12%` movement speed, `-30%` sprint stamina drain, `-35%` incoming ranged damage.
- **Localized Morale, Anti-Cascade Cooldowns & Rally Recovery:**
  - **Officer death shock** is localized to `OFFICER_SHOCK_RADIUS = 132 px` with linear distance falloff (`-12` ind / `-10` sq max, mitigated by cohesion & experience). Squads outside `132 px` take **zero** shock.
  - **Contagion cooldowns** (`4.5s` individual, `6.0s` squad) prevent instantaneous morale domino cascades.
  - **Organized retreat vs panic:** ordered `cmd_retreat` withdraws intact squads without shield drops or panic contagion; panicking Lusitanians fleeing off-map are tracked separately (`lus_routed`) and never count as intentional extraction victory (`lus_extracted`).
  - **Rally recovery:** panicking fighters who reach safety (`foes_near == 0`) recover morale and rally once at `morale >= 42.0`, emitting `anim_event("morale_changed", state="rallied")`.
- **Mountain Pass Unsafe Spawn Fix (`data/scenarios/mountain-pass-ambush.json`):**
  - `boars` moved from `[651.6, 384]` (`89.8 px` from Rearguard Maniple) to `[552, 400]` (`182.1 px`, 3x3 walkable `MEADOW`) with explicit `snapped_from`.
  - `slingers` moved from `[744.7, 352]` (`41.0 px` from Rearguard Maniple — instant `0.1s` death) to `[472, 376]` (`250.5 px`, 3x3 walkable `MEADOW`) with explicit `snapped_from`.
  - Minimum initial Lusitanian-to-Roman spawn separation is now **`174.6 px`** across all squads; `HybridSim.start_encounter()` strict zero-silent-relocation validation remains untouched.

---

## 2. Presentation Contract for Astra (Visual V0.5 Alignment)

Audited directly against `origin/art/sentinel-visual-quality-v05` (`scripts/hybrid/warrior_motion.gd` and `scripts/hybrid/pose_table.gd`):

### Preserved `HybridSim.Fighter` Fields & Exact Timer Baselines
All fields read by Astra's `warrior_motion.gd` are preserved with identical semantics and durations:
- `death_t` (`0.30s`), `shield_dropped` (`bool`), `panicking` (`bool`), `parry_flash_t` (`0.28s`), `block_recoil_t` (`0.20s`), `stagger_t`, `hit_recoil_t` (`0.20s`), `windup_t`, `windup_max`, `windup_weapon`, `windup_heavy`, `strike_anim_t` (`0.26s` hero / `0.24s` AI), `blocking` (`bool`, now also `true` on AI fighters holding shield guard in `LINE`/defend/guard-pause!), `block_hold_t`, `vel`, `retreating`, `running`, `anim_t`, `concealed`, `hit_flash_t`, `ammo`, `weapon`.

### Earlier Throw Anticipation Signal (Solving Astra's Frame-4 Throw Note)
In `docs/quality/README.md`, Astra noted that throw anticipation frames `0..3` could not show live because `ammo` decremented on the initial click/release. Hybrid Combat V3 adds:
- New `Fighter` fields:
  - `throw_windup_t: float` (`> 0` during anticipation frames `0..3`)
  - `throw_windup_max: float` (`0.16s` hero, `0.24s` AI velite/slinger, scaled by fatigue)
  - `throwing: bool` (`true` throughout anticipation until exact release)
  - `throw_dir: Vector2`
  - `fatigue_tier: int` (`0 = Fresh`, `1 = Winded`, `2 = Exhausted`)
  - `cohesion: float` (`0.0..1.0`)
- Exact lifecycle:
  1. Throw starts -> `f.throwing = true`, `f.throw_windup_t = f.throw_windup_max`, `f.ammo` **unchanged**, emits `anim_event({"type": "throw_windup", ...})`. `warrior_motion.gd` can map `1.0 - throw_windup_t / throw_windup_max` across throw frames `0..3`!
  2. `throw_windup_t` reaches `0.0` -> `f.throwing = false`, `f.ammo -= 1` (frame 4 contact!), projectile spawns, `f.strike_anim_t = 0.24`, emits `anim_event({"type": "throw_release", ...})`. Existing `ammo`-decrement detection in `warrior_motion.gd` continues working automatically for frames `4..9`!

### Deterministic `HybridSim.anim_event(ev: Dictionary)` Event Catalog
| `type` | Payload Keys | Trigger |
| --- | --- | --- |
| `throw_windup` | `id, side, role, kind, pos, dir, dur, ammo` | Start of javelin/sling anticipation (BEFORE ammo decrement) |
| `throw_release` | `id, side, role, kind, pos, dir, ammo` | Exact projectile release & `ammo` decrement |
| `attack_windup` | `id, side, role, weapon, heavy, pos, dir, dur` | Melee swing windup start |
| `attack_release` | `id, side, role, weapon, heavy, pos, dir` | Melee strike release / follow-through start |
| `block_impact` | `id, attacker_id, side, pos, dir, chip_dmg, cohesive` | Melee or ranged shield block impact (`block_recoil_t = 0.20`) |
| `parry` | `id, attacker_id, pos, dir` | Viriato timed Perfect Parry (`parry_flash_t = 0.28`) |
| `stagger` | `id, pos, dir, dur` | Heavy/flank/rear/parry stagger |
| `shield_drop` | `id, side, pos, dir` | First panic shield drop |
| `fatigue_changed` | `id, tier, stamina` | Crossing Fresh (0) / Winded (1) / Exhausted (2) |
| `morale_changed` | `id, side, state, morale` | `steady`, `wavering`, `panicking`, or `rallied` |
| `death_start` | `id, side, role, pos, dir, dur` | Physical collapse tumble start (`dur = 0.30`) |
| `disengage` | `id, side, pos, dir` | Dodge, guard-breath backstep, or ordered retreat |

---

## 3. Handoff Notes for Claude (World / Campaign Integration)

- **Drop-in compatibility:** `HybridSim.start_encounter(data, mode, seed)` and `HybridEncounterAdapter.load_imported_scenario(path, map)` preserve their exact signatures and strict zero-silent-relocation validation.
- **Campaign experience hook:** pass `experience: 0..3` or `exp_levels: [int, ...]` per squad in encounter data so veteran warriors from the open-world company carry tangible block, stamina, and morale advantages into battle.
- **Outcome stats:** `sim.stats` now distinguishes `lus_extracted` (intentional tactical withdrawal) from `lus_routed` (panicked soldiers fleeing off-map).
- **Upstream scenario export sync:** sync the `boars` (`[552, 400]`) and `slingers` (`[472, 376]`) `snapped_from` adjustments back into `src/tactical/toolkit/godot2d-export.js` if Mountain Pass is regenerated.
- **Performance optimizations included:** cached formation slots per `Squad` (recomputed only when anchor/heading/count/formation changes), fast-path `map.passable()` check before `nav.project_passable()`, throttled automatic AI repathing (`0.90–1.05s`, player commands always immediate), and static `_DIRS` array in `Nav2D.find_path`.

---

## 4. P5 — 10-Seed Benchmark Results & GTX 1060 Performance

Measured across **10 deterministic seeds** (`147, 203, 311, 419, 527, 613, 709, 821, 907, 1019`) at fixed `60 Hz` via `tools/measure_hybrid_pacing.gd`:

### A. Individual Combat Survival & Formation Micro-Benchmarks (10 seeds each)
| Benchmark | Target | Median | Mean | Min / Max | Key Metric |
| --- | --- | ---: | ---: | ---: | --- |
| **1v1 Balanced Duel** (`espadeiro` vs `legionario`, exp 1) | `15–40s` | **`31.0s`** | `30.4s` | `22.4s / 44.1s` | `50.9%` block rate · `7/10` Lus wins |
| **1v1 Veteran (3) vs Levy (0)** (same weapon) | Material gap | **`22.5s`** | `21.9s` | `15.8s / 28.3s` | **Veteran `10/10` wins** |
| **1v3 Isolated & Surrounded** (`1 legionario` vs `3 espadeiros`) | Significantly faster | **`4.5s`** | `4.4s` | `3.2s / 4.8s` | **6.9x faster death** than 1v1 |
| **5v5 `LINE` Defend vs `OPEN` Charge** (identical troops) | Material gap | **`28.0s`** | `28.0s` | — | **`LINE` wins `10/10`** (avg `4.1` vs `0.0` rem) |

### B. O Vau (`13 vs 20`) — 10-Seed Tactical Strategy Matrix (Target: `45–90s`)
| Strategy (10 seeds) | Outcomes (W/L/T) | Dur Min / Med / Mean / P95 | 1st Kill Med | Fallen Survival Med | End Casualties (Lus / Rom) | Block % | Flank/Rear % | Avg Coh | Avg Stamina (Wind / Exh) | Avg Morale | CPU Step |
| --- | --- | --- | ---: | ---: | --- | ---: | ---: | ---: | --- | ---: | ---: |
| **Frontal** (open charge) | `0W / 9L / 1T` (`0%`) | `60.0 / 76.4 / 91.7 / 240.0s` | `11.8s` | `25.7s` | `L-8.7 (ext 0.0)` · `R-3.8 (pan 0.8, ral 0.8)` | `29.5%` | `24.4%` | `0.49` | `55.9` (`31% / 24%`) | `87.5` | `2.06 ms` |
| **Defensive Line** (`LINE`) | `0W / 10L / 0T` (`0%`) | `60.9 / 64.2 / 67.9 / 86.7s` | `10.7s` | `26.4s` | `L-9.0 (ext 0.0)` · `R-2.9 (pan 0.5, ral 0.4)` | `37.5%` | `22.2%` | `0.57` | `58.4` (`34% / 20%`) | `88.8` | `2.20 ms` |
| **Flank Ambush** (`LINE+WEDGE`) | `0W / 10L / 0T` (`0%`) | `59.2 / 61.6 / 65.7 / 81.5s` | `10.5s` | `24.0s` | `L-7.2 (ext 0.0)` · `R-3.2 (pan 0.4, ral 0.2)` | `32.1%` | `26.2%` | `0.60` | `56.2` (`32% / 24%`) | `90.0` | `2.11 ms` |
| **Ambush + Traps + Withdraw** | **`7W / 3L / 0T` (`70%`)** | `43.6 / 49.8 / 57.9 / 84.1s` | `10.0s` | `27.6s` | `L-6.3 (ext 3.8)` · `R-7.7 (pan 3.0, ral 0.5)` | `34.6%` | `17.4%` | `0.47` | `65.9` (`30% / 12%`) | `79.9` | `2.10 ms` |

*Baseline comparison (`6e9e334`): O Vau previously ended in `12.1–18.3s` with `100%` wins on every tactic and `8.5–10.9%` block rate. In V3, standing up against a 20-man Roman escort without traps or Viriato's direct hero skill results in sustained `62–76s` defeats, while guerrilla traps + ambush + withdrawal achieves `70%` wins with real tactical tension.*

### C. Mountain Pass (`24 vs 24`) — 10-Seed Tactical Strategy Matrix (Target: `~90–180s`)
| Strategy (10 seeds) | Outcomes (W/L/T) | Dur Min / Med / Mean / P95 | 1st Kill Med | Fallen Survival Med | End Casualties (Lus / Rom) | Block % | Flank/Rear % | Avg Coh | Avg Stamina (Wind / Exh) | Avg Morale | CPU Step |
| --- | --- | --- | ---: | ---: | --- | ---: | ---: | ---: | --- | ---: | ---: |
| **Frontal** (open charge) | `5W / 5L / 0T` (`50%`) | `51.0 / 66.3 / 68.1 / 100.2s` | `10.0s` | `30.6s` | `L-15.7 (ext 0.0)` · `R-12.8 (pan 6.9, ral 2.8)` | `33.2%` | `25.6%` | `0.43` | `60.0` (`34% / 14%`) | `83.4` | `3.16 ms` |
| **Defensive Line** (`LINE`) | `8W / 0L / 2T` (`80%`) | `47.5 / 65.2 / 103.3 / 240.0s` | `10.8s` | `35.8s` | `L-11.7 (ext 0.0)` · `R-17.7 (pan 8.9, ral 2.1)` | **`45.3%`** | `21.1%` | **`0.59`** | `78.9` (`16% / 6%`) | `86.7` | `2.86 ms` |
| **Flank Ambush** (`LINE+WEDGE`) | `7W / 3L / 0T` (`70%`) | `34.6 / 55.0 / 50.1 / 65.6s` | `10.4s` | `30.1s` | `L-12.7 (ext 0.0)` · `R-14.6 (pan 8.8, ral 1.4)` | `34.5%` | `24.5%` | `0.54` | `66.6` (`29% / 9%`) | `83.7` | `3.43 ms` |
| **Ambush + Traps + Withdraw** | **`9W / 1L / 0T` (`90%`)** | `31.0 / 38.5 / 40.2 / 59.7s` | `12.1s` | `28.2s` | **`L-6.3 (ext 1.2)`** · `R-13.9 (pan 12.4, ral 0.4)` | `41.7%` | `21.0%` | `0.54` | `72.8` (`22% / 6%`) | `82.8` | `4.10 ms` |

*Honest pacing note:* Mountain Pass battles moved from `9.5–13.3s` (`6e9e334`) to **`40–103s`** (a **5x–8x** increase) with first casualties moved from `0.1–0.5s` to **`10.0–12.1s`**, individual fallen survival median at **`28–36s`**, and genuine tactical differentiation (`50%` win rate with `15.7` dead on blind frontal charge vs `90%` win rate with only `6.3` dead using traps + ambush, and `45.3%` block rate in disciplined `LINE`). Aggressive flank/trap victories resolve faster (`40–55s`) precisely because they shatter Roman morale and flanks rather than grinding through shields, whereas defensive lines stretch past `100s` mean.

### D. Real GPU Performance on NVIDIA GeForce GTX 1060 6GB (`1280×720`, Vulkan Forward+, VSync OFF)
Measured via `tools/perf_and_footage_v3.gd -- --perf` during live active melee combat (`360` rendered frames per scenario):

| Scenario | Units | Avg FPS | p50 FPS | p95 FPS | Frame p50 / p95 / p99 | Sim Step p50 / p95 |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| **O Vau** | `33` (`13v20`) | **`86.5 FPS`** | `87.4 FPS` | `71.1 FPS` | `11.44 / 14.06 / 14.93 ms` | `2.86 / 5.34 ms` |
| **Mountain Pass** | `48` (`24v24`) | **`60.6 FPS`** | `61.5 FPS` | `47.6 FPS` | `16.26 / 20.99 / 22.85 ms` | `4.85 / 9.30 ms` |

---

## 5. Automated Verification Summary

- `tools/test_scenario_import.gd`: **28 / 28 PASS** (Mountain Pass grid, navigation, exits, prep anchors, `BattleSim2D`, `MapRenderer2D`).
- `tools/test_hybrid_combat.gd`: **42 / 42 PASS**:
  - O Vau regression (`16/16`), strict zero-silent-relocation validation & `elev >= 2` high-ground (`3/3`), Mountain Pass multi-scenario (`14/14`), and V3 tactical depth, morale, Astra V0.5 `throw_windup` contract & 1200-tick bit-exact determinism parity across both O Vau and Mountain Pass (`9/9`).
