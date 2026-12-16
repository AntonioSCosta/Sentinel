# SENTINEL: EAGLES' ROAD — Hybrid Combat V3.1 Integration Support & QA Report

**Branch:** `feature/sentinel-hybrid-v31-integration-qa` (branched from provisionally approved Hybrid Combat V3 @ `87ed448`)  
**Scope:** Campaign integration verification & blockers (P1), empirical balance-risk forensics & confirmed simulation defect fixes (P2), real GTX 1060 scalability profiling (P3), and Gameplay Review Build (P4).  
**Balance Policy:** **ZERO combat balance parameters were changed in V3.1.** All damage, HP, stamina, block, morale, and trap constants remain bit-identical to `87ed448`. Confirmed simulation and UI performance defects are isolated and documented separately from proposed balance adjustments awaiting owner approval.

---

## Executive Summary

| Workstream | Status | Headline Result |
|---|---|---|
| **P1 — Campaign Integration Support** | **READY FOR V0.7** | `HybridEncounterAdapter.from_campaign_request()` & `to_campaign_result()` plus `HybridMain` campaign signals satisfy all 5 requirements of `BATTLEFIELD-CONTRACT-V06.md`. Supports arbitrary real rosters, XP ranks, health %, weapons/shields/armor, objectives, 1-warrior solo companies, and both **O Vau** and **Mountain Pass** with 100% `warrior_id` preservation and strict refusal on invalid battlefields. |
| **P2 — Balance Risk Investigation** | **EVIDENCE DELIVERED (0 balance changes)** | **100% (3/3) of 240s timeouts were confirmed simulation defects**, not stalemates — both defects fixed (`0/20` timeouts verified). **Mountain Pass** currently arms 4 free simultaneous obstruction traps, creating a dominant strategy (`10/10` wins, `32.1s` median / `23.8s` min, `16.6` Romans hit, only `3.0` Lusitanian casualties). **O Vau** 1 trap swings win rate `3/10 -> 7/10`, with diminishing returns on trap 2 (`8/10`). |
| **P3 — GTX 1060 Scalability (720p & 1080p)** | **BENCHMARKED + UI DEFECT FIXED** | Fixed an `8.0 ms/frame` HUD `StyleBoxFlat` per-frame allocation defect in `HybridHud.sync()`. **`N=48` jumped from `35.3 FPS` -> `100.5 FPS` (720p) and `30.3 FPS` -> `96.1 FPS` (1080p)** (`p95 >= 69.9 FPS`). At `N=80/120/200`, the GTX 1060 GPU is **not** the bottleneck (`draw/gpu <= 7.7 ms` at 1080p); CPU simulation scales quadratically $O(N^2)$ (`5.5 ms` -> `12.4 ms` -> `26.1 ms` -> `64.7 ms`). |
| **P4 — Gameplay Review Build** | **DELIVERED (V3 PRESERVED)** | Existing `SENTINEL-Hybrid-Combat-V3.exe` (`87ed448`) left completely untouched. New standalone `SENTINEL-Hybrid-Review-V31.exe` + Desktop launcher `Play-SENTINEL-Review-V31.bat` provide 1-click access to **Balanced Duel (1v1)**, **Small Skirmish (6v8)**, **O Vau (13v20)**, and **Mountain Pass (24v24)** with discreet discoverable controls (`F1 ?` + picker strip). |

---

## P1 — Campaign Integration Support (Handoff for Claude V0.7)

### 1.1 Contract Verification Against `BATTLEFIELD-CONTRACT-V06.md`

Audited against `origin/integration/sentinel-open-world-v06` (`docs/BATTLEFIELD-CONTRACT-V06.md`, `scripts/bridge/battle_request_adapter.gd`, `scripts/bridge/battle_result_adapter.gd`, `scripts/bridge/hybrid_campaign_adapter.gd`, and `data/campaign/world_rules.json`).

| V0.6 Contract Requirement | V3 Baseline (`87ed448`) | V3.1 Status | Implementation |
|---|---|---|---|
| **1. Read `request.battlefield.scenario` & refuse loudly if invalid** | Not implemented (always standalone picker) | **Resolved** | `HybridEncounterAdapter.from_campaign_request(req, rules, map)` loads `res://` path via `ScenarioMapLoader`, validates strictly, and returns `{ok: false, error: ...}` with **zero silent fallback**. `HybridMain` emits `encounter_failed(reason)`. |
| **2. Fight with arbitrary real campaign roster (never scenario default roster)** | Hardcoded fixed role arrays; no `warrior_id`, `health%`, `xp`, `equipment` | **Resolved** | Scenario squads are used **strictly as spawn anchors**. Every Lusitanian from `request.sides[0].warriors` spawns 1-to-1 with `warrior_id`, `warrior_name`, `role`, `health` (`1..100%` of `max_hp`), `xp` -> `experience` (`0..3` matching `world_rules.xp.ranks`), `armor` (`+12/+24/+36` HP), `weapon_power` (`dmg_mult`), and `shield` (`guard_mult`). Every Roman group in `request.sides[1].groups` spawns exact headcounts tagged with `roman_group_id`. |
| **3. Solo hero / 0-squad campaign company support** | `validate_encounter()` rejected `squads.is_empty()` | **Resolved** | `validate_encounter()` now allows `squads.is_empty()` cleanly (supports both 1-warrior campaign companies and P4 1v1 Duel). `HybridHud` hides squad/order rows automatically when `lus_squads.is_empty()`. |
| **4. Preserve non-`viriato` / non-`chefe` leaders & group assignments** | Assumed `viriato` hero and 3 or 5 fixed squads | **Resolved** | Selects `chefe` warrior if present, otherwise first warrior in `sides[0].warriors`, as the player-controlled hero while retaining their exact `warrior_id`. Remaining warriors preserve their campaign `group_id` (`g1..g5`) onto available map spawn anchors (wrapping deterministically if a company has more groups than authored anchors). |
| **5. Emit canonical `sentinel.encounter.result` v1 preserving 100% warrior identities** | No canonical result serializer | **Resolved** | `HybridEncounterAdapter.to_campaign_result(sim, req, rules)` echoes `encounter_id`, `snapshot_revision`, `seed`, maps outcome (`vitoria` / `derrota` / `retirada`), includes **every `warrior_id` from `request.sides[0].warriors` exactly once** (`status`, `health`, `kills`, `damage_dealt`), conserves Roman headcounts per `roman_group_id` (`survived + wounded + killed + routed == initial_count`), and reports cargo/provisions and `allow_anytime_withdraw` without duplicating campaign economy/save logic. |
| **6. Campaign scene border signals on `HybridMain`** | Standalone scene only | **Resolved** | Added V0.6-compatible border properties & signals to `HybridMain`: `campaign_request: Dictionary`, `campaign_rules: Dictionary`, `signal encounter_finished(result: Dictionary)`, `signal encounter_failed(reason: String)`, `signal returned()`. |

### 1.2 Exact Integration API for Claude V0.7

```gdscript
# 1. Host scene instantiates res://scenes/hybrid_combat.tscn (HybridMain)
main.campaign_request = request_dict          # sentinel.encounter.request v1 (with optional battlefield block)
main.campaign_rules = world_rules_dict        # data/campaign/world_rules.json
main.encounter_finished.connect(_on_battle_done)
main.encounter_failed.connect(_on_battle_failed)
main.returned.connect(_on_battle_returned)
add_child(main)

# Or headless / direct adapter usage:
var adapted := HybridEncounterAdapter.from_campaign_request(request_dict, world_rules_dict, map)
if not bool(adapted["ok"]):
    # Handle strict validation refusal (never silently fall back!)
    push_error(str(adapted["error"]))
sim.start_encounter(adapted["encounter"], HybridSim.ControlMode.MODE_B_HYBRID, int(request_dict["seed"]))
# ... run battle ...
var result_v1 := HybridEncounterAdapter.to_campaign_result(sim, request_dict, world_rules_dict)
```

### 1.3 Verified Compatibility Edge Cases (`tools/test_hybrid_combat.gd` Section `[5/5]`)
- **11-warrior custom company** (no `chefe` role, mixed `health: 40..100`, `xp: 0..220`, `weapon_power`, `shield`, `armor`) deployed onto **Mountain Pass** (`res://data/scenarios/mountain-pass-ambush.json`) against **15 Romans in 2 groups**: exact headcounts, exact attribute propagation, `0` missing warrior IDs in `sentinel.encounter.result` v1, exact Roman headcount conservation.
- **1-warrior solo hero company** on **O Vau** with cargo/cart (`assalto-coluna`) and night sky (`sky: 2`): validates, spawns, and finishes cleanly without requiring auxiliary squads.
- **Invalid battlefield path** (`res://data/scenarios/does-not-exist.json`): refuses cleanly with `ok == false` and explicit error string (zero silent fallback to O Vau).
- **Non-interference:** Campaign rules, saves, and economy remain 100% owned by Claude's campaign layer; V3.1 only reads `request` + `world_rules` and returns `sentinel.encounter.result` v1.

---

## P2 — Balance Risk Investigation (Evidence Only — No Balance Changes Applied)

All balance measurements below were collected on **unmodified V3 combat constants (`87ed448`)** across 10 deterministic seeds (`[147, 203, 311, 419, 527, 613, 709, 821, 907, 1019]`) using `tools/qa_p2_investigate.gd`.

### 2.1 Investigation 1: 240-Second Timeout Cases — Stalemate vs Simulation Defect

In V3 (`87ed448`), 3 of 20 tested strategy-seeds hit the `240.0s` time limit (`o-vau/frontal seed=527`, `mountain-pass/defensive_line seed=419`, `mountain-pass/defensive_line seed=1019`). Forensic tracing proved **100% (3/3) were pure simulation defects — zero genuine tactical stalemates**:

| Case (`87ed448` Unmodified) | Last Combat Tick | Idle Gap | Forensic Root Cause |
|---|---:|---:|---|
| `o-vau / frontal` `seed=527` | `46.8s` | **`193.2s`** | **Defect #1 (Melee Obstacle Snagging):** Last Lusitanian melee fighters stood on the west bank of the stream (`x≈400`) targeting a Roman Velite across the impassable stream (`x≈460`). `_step_squad` moved directly toward `foe.pos` without checking `nav.clear_line`, walking permanently into the water tile. |
| `mountain-pass / defensive_line` `seed=419` | `44.9s` | **`195.1s`** | **Defect #2 (Routed Roman Squad Rally Deadlock):** When a Roman squad routed, `_step_ai` set `order = "retreat"` without updating `rsq.goal_anchor = roman_exit`. Individual Romans then rallied (`_try_rally_fighter`) while still inside the `routed=true` squad, freezing indefinitely near the map edge without extracting or fighting. |
| `mountain-pass / defensive_line` `seed=1019` | `42.5s` | **`197.5s`** | **Defect #2 (Same Root Cause):** Routed Roman squad rallied in place (`morale < 38`) and never reached `roman_exit`. |

#### Defect Fixes Applied Separately in V3.1 (`scripts/hybrid/hybrid_sim.gd`)
1. **Obstacle-aware melee target & detour:** `_pick_duel_target()` penalizes cross-obstacle targets (`+140.0` when `d > 26px` and `not nav.clear_line()`), and `_step_squad()` routes around impassable rivers/cliffs via cached `nav.find_path()` (`f.detour_cd = 0.90s`) instead of walking into walls.
2. **Routed squad exit hygiene:** Routed Roman squads set `rsq.goal_anchor = roman_exit`, `_try_rally_fighter()` refuses to rally fighters belonging to permanently routed squads (`sq.routed and sq.morale < 38.0`), and retreating Romans extract cleanly within `38px` of `roman_exit`.

#### Post-Fix Verification (`tools/qa_p2_investigate.gd -- --part=timeouts`)
- **`o-vau / frontal` (10/10 seeds):** **0 timeouts** (`41.3s – 69.6s`; `seed=527` now resolves cleanly as `DEFEAT` in **`56.6s`**).
- **`mountain-pass / defensive_line` (10/10 seeds):** **0 timeouts** (`37.0s – 75.3s`; `seed=419` resolves as `VICTORY` in **`53.6s`**, `seed=1019` as `VICTORY` in **`37.7s`**).

---

### 2.2 Investigation 2: Trap Dominance & Repeated Trap Use (10 Seeds × 5 Variants)

To separate genuine trap power from artificial automated remote triggering, five variants were tested on both maps using identical Mode A orders (`no_traps_combat` vs `prox_1_trap` where a real squad walks up to the trap, vs `remote_1_trap`, `remote_2_traps`, and `remote_all_traps`):

#### O Vau (13 Lusitanians vs 20 Romans — 2 Traps Available)

| Variant | Wins (/10) | Dur Med (Min–Max) | 1st Contact | 1st Kill | 1st Panic | 1st Rout | Traps Fired | Trap Hits / Kills | Lus Lost (Ext) | Rom Lost (Pan) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `no_traps_combat` | **3/10** | `67.3s` (`47.7–82.6s`) | `0.5s` | `13.0s` | `31.2s` | `31.2s` | `0.0` | `0.0 / 0.0` | `8.0` (`2.4`) | `4.4` (`0.9`) |
| `prox_1_trap` (walk-up) | **7/10** | `49.3s` (`47.1–82.3s`) | `0.5s` | **`2.8s`** | `14.6s` | `16.2s` | `1.0` | `7.0 / 0.0` | `6.6` (`5.3`) | `7.2` (`2.0`) |
| `remote_1_trap` | **7/10** | `51.9s` (`48.4–83.4s`) | `0.5s` | `10.0s` | `25.8s` | `24.3s` | `1.0` | `7.9 / 0.7` | `6.5` (`5.0`) | `7.9` (`3.3`) |
| `remote_2_traps` | **7/10** | `49.8s` (`43.6–84.1s`) | `0.5s` | `10.0s` | `25.3s` | `24.1s` | `1.2` | `8.2 / 0.8` | `6.3` (`3.8`) | `7.7` (`3.0`) |
| `remote_all_traps` | **8/10** | `49.5s` (`30.3–83.2s`) | `0.5s` | `10.0s` | `20.4s` | `23.1s` | `2.0` | `9.6 / 0.7` | `5.6` (`3.2`) | `7.3` (`4.9`) |

#### Mountain Pass (24 Lusitanians vs 24 Romans — 4 Obstruction Anchors Armed as Traps)

| Variant | Wins (/10) | Dur Med (Min–Max) | 1st Contact | 1st Kill | 1st Panic | 1st Rout | Traps Fired | Trap Hits / Kills | Lus Lost (Ext) | Rom Lost (Pan) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `no_traps_combat` | **9/10** | `48.9s` (`33.3–62.7s`) | `1.2s` | `12.1s` | `23.8s` | `37.5s` | `0.0` | `0.0 / 0.0` | `9.2` (`4.6`) | `12.9` (`10.5`) |
| `prox_1_trap` (walk-up) | **10/10** | `50.1s` (`27.7–55.3s`) | `1.2s` | `11.9s` | `18.2s` | `27.1s` | `0.9` | `1.8 / 0.1` | `5.9` (`8.2`) | `14.1` (`12.3`) |
| `remote_1_trap` | **9/10** | `42.6s` (`35.1–62.7s`) | `1.2s` | `12.1s` | `22.7s` | `35.1s` | `1.0` | `1.1 / 0.0` | `7.4` (`3.2`) | `13.2` (`11.6`) |
| `remote_2_traps` | **9/10** | `38.5s` (`31.0–59.7s`) | `1.2s` | `11.6s` | `19.6s` | `24.1s` | `2.0` | `4.9 / 1.1` | `6.3` (`1.2`) | `13.9` (`12.4`) |
| `remote_all_traps` | **10/10** | **`32.1s` (`23.8–51.7s`)** | `1.2s` | `10.0s` | `18.1s` | **`18.9s`** | **`4.0`** | **`16.6 / 1.2`** | **`3.0`** (`1.7`) | **`15.4` (`14.2`)** |

#### Findings on Trap Dominance
1. **Mountain Pass has a confirmed dominant trap-chaining strategy (`remote_all_traps`):** `HybridEncounterAdapter.from_imported_scenario()` currently converts **all 4** `obstruction` preparation anchors on Mountain Pass into **4 free, simultaneously armed AoE traps** (`radius 84–88px`, `30–34 dmg`, `1.65–1.80s stagger`, `-20 to -22 morale` each). Unlike `G4Planner2D` (which enforces a 5-point prep budget so at most 1–2 obstructions are built), V3 arms all 4 for free. Chaining all 4 hits **`16.6` Romans**, cuts Lusitanian casualties by **67%** (`9.2 -> 3.0`), triggers Roman routs at **`18.9s`**, and collapses battle duration to **`32.1s` median (`23.8s` min)**.
2. **O Vau trap impact is strong but bounded:** A single well-timed trap hits `7.0–7.9` Romans in the narrow road column (`3/10 -> 7/10` wins), with modest marginal gain on the 2nd trap (`7/10 -> 8/10`). Crucially, when a squad actually walks up to trigger the trap (`prox_1_trap`), Road Velites punish the exposed flanker immediately (`1st Kill` drops from `10.0s` to **`2.8s`**).
3. **Mountain Pass baseline win rate is already Lusitanian-favored (`9/10` with 0 traps):** Even with zero traps, `no_traps_combat` wins `9/10` because Lusitanians start in elevated cover with superior ranged slingers while Romans march down the central defile, and the Lusitanian victory condition counts early extraction after `>= 4` Roman casualties/routs.

### 2.3 Player Intervention Window & Early Endings

- **Without trap chaining:** First kill occurs at **`10.0–13.0s`**, first panic at **`22.7–31.2s`**, and first full squad rout at **`31.2–37.5s`**, with median battle duration **`48.9–67.3s`** (`min 33.3s` on Mountain Pass, `min 47.7s` on O Vau). This gives the player a real **20–35s tactical window** to read the opening clash, reposition squads, and choose whether to commit or extract.
- **With Mountain Pass 4-trap chaining (`remote_all_traps`):** First rout collapses to **`18.9s`** and shortest battles end in **`23.8s`**, which is noticeably shorter than the provisional 24v24 target (`90–180s`) and leaves minimal counter-play once the ambush springs.
- **Why Mountain Pass `defensive_line` & `no_traps` still run `~45–50s` instead of `90–180s`:** Once `10–14` Romans panic/rout (out of 24), `allow_extract_victory` + Roman squad collapse ends the engagement around `45–55s` before grinding every last Legionary to 0 HP.

### 2.4 Automatic Tactics vs Actual Interactive Gameplay

Empirical comparison reveals two major divergences between automated Mode A benchmarks and real human play:
1. **Automated remote trap triggering hides physical exposure risk:** On O Vau, `remote_1_trap` had `1st Kill = 10.0s`, whereas `prox_1_trap` (physically moving a unit into interaction radius) exposed the triggerer to Roman Velite javelins (`1st Kill = 2.8s`). Real players must weigh who runs the risk of springing the trap.
2. **Mode A scripts understate Mode B hero survivability & tactical agency:** In Mode B, a human player controls Viriato directly — using active Caetra Perfect Parry, directional dodges, aimed high-ground javelins, and selective disengagement to survive far longer and break enemy cohesion locally without sacrificing a whole squad. Conversely, human players cannot issue simultaneous pixel-perfect 0-tick orders to 5 squads while dueling without using Tactical Pause (`Space`).

### 2.5 Proposed Balance Adjustments (NOT Applied — Awaiting Owner Approval)

If approved for a dedicated follow-up balance pass (separate from V3.1), the evidence supports three targeted, surgical levers:
1. **Cap armed traps per battlefield / respect prep budget:** Arm at most **1–2 obstruction traps** on Mountain Pass (matching `G4Planner2D`'s prep budget) or add a short re-arm/trigger cooldown and require physical proximity for activation, eliminating 4-trap chaining (`16.6` hits -> `~4–6` hits).
2. **Tighten trap AoE / morale shock slightly:** Reduce `log_trap` / `rock_trap` morale shock from `-20 / -22` to `-12 / -14` and radius from `84 / 88 px` to `64 / 68 px` so traps create a decisive tactical opening (stagger + disruption) rather than instant squad routs at `18.9s`.
3. **Raise Mountain Pass 24v24 Roman resilience / extraction threshold:** Increase the Roman casualty/rout threshold required for early Lusitanian extraction victory on 24v24 maps from `4` to `8–10` (or scale with Roman roster size, e.g., `ceil(rom_initial * 0.35)`), extending Mountain Pass battles closer to the `90–180s` target without artificially multiplying HP.

---

## P3 — GTX 1060 Performance Scalability Benchmark

Measured on real hardware (**NVIDIA GeForce GTX 1060 6GB**, Vulkan 1.4.312 Forward+, VSync OFF, 180 rendered active-melee frames per point) using `tools/perf_scalability_v31.gd` across **48, 80, 120, and 200 soldiers** at both **720p (`1280×720`)** and **1080p (`1920×1080`)**.

### 3.1 Confirmed UI Performance Defect Fixed in V3.1

Baseline profiling on `87ed448` uncovered a severe non-simulation regression in `HybridHud.sync()`: every frame, it allocated **21 new `StyleBoxFlat` resources** and called `add_theme_stylebox_override()` on HUD buttons, triggering a full Godot GUI theme invalidation and canvas batch rebuild costing **`7.8–9.0 ms/frame` in GDScript + `~10–13 ms/frame` in extra GUI draw/submit overhead**.

Caching StyleBoxes once at startup and only swapping overrides on state change reduced `hud` cost from **`7.8–9.0 ms` -> `0.13–0.26 ms`** (**~60× faster**), nearly **tripling real-world FPS at 48 soldiers**!

### 3.2 Baseline (`87ed448`) vs Post-HUD-Fix (`V3.1`) — `1280×720` (GTX 1060 6GB)

| Soldiers | Baseline FPS (avg / p50 / p95) | **V3.1 FPS (avg / p50 / p95)** | V3.1 Frame (p50 / p95 / p99) | V3.1 Sim (p50 / p95) | V3.1 Sim (norm / ai-tick) | Ren | HUD | Draw/GPU |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **48** | `35.3 / 36.3 / 29.7` | **`100.5 / 100.9 / 70.3`** | `9.91 / 14.22 / 15.07 ms` | `5.39 / 9.82 ms` | `5.10 / 9.01 ms` | `0.53 ms` | `0.13 ms` | `3.87 ms` |
| **80** | `26.7 / 28.3 / 20.7` | **`50.2 / 52.6 / 31.5`** | `19.02 / 31.79 / 36.38 ms` | `12.89 / 24.77 ms` | `12.57 / 23.93 ms` | `0.92 ms` | `0.17 ms` | `5.05 ms` |
| **120** | `17.3 / 20.1 / 12.5` | **`28.5 / 29.6 / 17.2`** | `33.77 / 58.26 / 64.33 ms` | `26.43 / 52.15 ms` | `25.26 / 48.93 ms` | `1.32 ms` | `0.19 ms` | `5.83 ms` |
| **200** | `7.3 / 8.2 / 4.7` | **`12.9 / 13.7 / 7.3`** | `73.14 / 137.23 / 146.24 ms` | `64.21 / 128.05 ms` | `61.06 / 123.92 ms` | `2.18 ms` | `0.26 ms` | `6.49 ms` |

### 3.3 Baseline (`87ed448`) vs Post-HUD-Fix (`V3.1`) — `1920×1080` (GTX 1060 6GB)

| Soldiers | Baseline FPS (avg / p50 / p95) | **V3.1 FPS (avg / p50 / p95)** | V3.1 Frame (p50 / p95 / p99) | V3.1 Sim (p50 / p95) | V3.1 Sim (norm / ai-tick) | Ren | HUD | Draw/GPU |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **48** | `30.3 / 31.5 / 22.9` | **`96.1 / 95.5 / 69.9`** | `10.47 / 14.30 / 15.82 ms` | `5.46 / 10.27 ms` | `5.05 / 9.33 ms` | `0.55 ms` | `0.13 ms` | `4.33 ms` |
| **80** | `23.0 / 24.1 / 17.4` | **`54.6 / 54.0 / 33.9`** | `18.53 / 29.50 / 31.71 ms` | `12.36 / 23.92 ms` | `11.12 / 23.15 ms` | `0.89 ms` | `0.16 ms` | `5.13 ms` |
| **120** | `17.6 / 18.3 / 13.0` | **`29.2 / 29.9 / 17.0`** | `33.41 / 58.95 / 62.04 ms` | `26.07 / 51.23 ms` | `24.20 / 49.98 ms` | `1.33 ms` | `0.20 ms` | `5.82 ms` |
| **200** | `9.9 / 10.5 / 6.0` | **`12.8 / 13.4 / 7.3`** | `74.80 / 137.00 / 145.35 ms` | `64.67 / 126.69 ms` | `61.55 / 124.97 ms` | `2.18 ms` | `0.26 ms` | `7.69 ms` |

### 3.4 Main Bottleneck Breakdown

1. **Production scale (`N <= 48`, O Vau & Mountain Pass) is now well above 60 FPS on GTX 1060 at BOTH 720p (`100.5 FPS`, `p99 15.07 ms`) and 1080p (`96.1 FPS`, `p99 15.82 ms`).**
2. **The GTX 1060 GPU is NOT the bottleneck:** Switching from `720p` to `1080p` adds only `+0.46 ms` at `N=48` and `+1.20 ms` at `N=200`. Even with **200 active soldiers at 1080p**, total rendering (`ren + hud + draw/gpu`) is only **`10.13 ms`** (`~98 FPS` GPU headroom).
3. **Primary Scaling Bottleneck (`N >= 80`): Quadratic $O(N^2)$ CPU Simulation (`HybridSim.step()`):**
   - Sim `p50` scales cleanly as $N^2$: `5.4 ms` (`N=48`) -> `12.4 ms` (`N=80`, `2.3×`) -> `26.1 ms` (`N=120`, `4.8×`) -> `64.7 ms` (`N=200`, `12.0×`).
   - Every 9th tick (`0.15s` AI tick), `_step_ai` doubles step cost (`ai-tick` reaches `23.9 ms` at `N=80`, `50.0 ms` at `N=120`, `125.0 ms` at `N=200`).
   - Exact hot loops in `scripts/hybrid/hybrid_sim.gd`: `_separation_vec()` (all-pairs per fighter per tick), hard depenetration pass (all-pairs per tick), `_count_side_near()` + cohesion/support neighbor counts (all-pairs per AI tick), and `_pick_duel_target()` (all-pairs every 8 ticks).
   - **Recommended future optimization (if battles > 60 soldiers are targeted):** Reuse the deterministic cell-sorted spatial hash grid proven on `perf/sentinel-2d-large-battles` (cell size `48px` for separation/cohesion/depenetration, `96px` for target search), keeping iteration in deterministic `fighter.id` order to preserve bit-exact replays.

---

## P4 — Gameplay Review Build & Deliverable Verification

- **Preserved V3 Executable (Untouched):**
  - `C:\Users\joseb\OneDrive\Desktop\SENTINEL-Hybrid-Combat-V3\SENTINEL-Hybrid-Combat-V3.exe` (original timestamp `2026-12-15 00:24:54`, `115,346,776` bytes — verified completely untouched).
- **New V3.1 Gameplay Review Executable & Launcher:**
  - Executable: `C:\Users\joseb\OneDrive\Desktop\SENTINEL-Hybrid-Review-V31\SENTINEL-Hybrid-Review-V31.exe`
  - Desktop Launcher: `C:\Users\joseb\OneDrive\Desktop\Play-SENTINEL-Review-V31.bat` (and folder copy `Play-Hybrid-Review-V31.bat`)
  - Launch options supported both via the launcher menu, CLI flags (`--scenario=duel|skirmish|o-vau|mountain-pass`, `--mode=a|b`), and the in-game 2×2 Scenario Picker:
    1. **Balanced Duel (`1 vs 1`)** — Open dry road on O Vau (`allow_extract_victory = false`, squad/order HUD rows auto-hidden) for isolated review of stamina, directional blocking, guard pauses, and Perfect Parry.
    2. **Small Skirmish (`6 vs 8`)** — Fast 2-squad ford clash with formations, flanks, and one timber trap.
    3. **O Vau (`13 vs 20`)** — Full convoy ambush regression encounter.
    4. **Mountain Pass (`24 vs 24`)** — Full Freebuff imported pass encounter (Mode B Hybrid & Mode A Pure Tactical).
- **Discoverable Controls (Non-Intrusive, English-Only):**
  - Discreet single-line control key on the Scenario Picker (`WASD Move · LMB Strike · RMB Block/Parry · Q Weapon · F Javelin · E Trap · 1-5 Squads · Space Pause · F1 Controls`).
  - Always-visible compact `F1 ?` button in the top HUD bar opening the clean key-reference overlay on demand.
- **Visual Regression Verification:**
  - Verified on real GPU captures (`captures/01_review_picker_v31.png`, `02_balanced_duel_v31.png`, `03_small_skirmish_v31.png`): **zero** circular discs or halos underneath soldiers, English-only player-facing UI, Astra's base art unmodified.

---

## Automated Verification Summary

| Suite | Result | Details |
|---|---|---|
| `tools/test_hybrid_combat.gd` | **50 / 50 PASS** | O Vau regression, strict validation, Mountain Pass, V3 pacing/Astra V0.5/determinism, plus Section `[5/5]` V3.1 P1 campaign integration, P2 routed-squad defect regression, and P4 review scenarios. |
| `tools/test_scenario_import.gd` | **28 / 28 PASS** | Imported scenario integrity, navigation, planner, and renderer checks. |
| `tools/qa_p2_investigate.gd -- --part=timeouts` | **0 / 20 Timeouts** | All 10 `o-vau/frontal` and 10 `mountain-pass/defensive_line` seeds resolve cleanly (`37.0s – 75.3s`). |
| Exported `.exe` CLI Smoke (`SENTINEL-Hybrid-Review-V31.exe`) | **6 / 6 PASS** | Picker, `duel`, `skirmish`, `o-vau`, `mountain-pass (Mode B)`, and `mountain-pass (Mode A)` all boot and exit cleanly (`exit=0`). |
