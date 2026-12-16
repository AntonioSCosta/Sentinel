# Sentinel — Eagles' Road V0.7.1: Combat Integration (Hybrid Combat V3.1)

Branch `integration/sentinel-open-world-v071`, from the accepted V0.7 baseline (`integration/sentinel-open-world-v07`,
`f20d664`). Source: Antigravity's `feature/sentinel-hybrid-v31-integration-qa`, commits `e305f9d` (code) and `f879f43`
(QA tools and report), both on V3 `87ed448`. The branch was **not merged**: each V3.1 change was read and taken, adapted
or left out on its own, by hand, against the V0.7 code. `main` is untouched. No combat value was changed.

Launcher: `SENTINEL-OPEN-WORLD-V0.7.1.bat` (checkout `C:\Users\joseb\sentinel-2d-v071`, exe
`SENTINEL-EaglesRoad-V0.7.1.exe`). The V0.7 launcher stays as it was.

## What was taken, adapted or left out

| V3.1 change (`e305f9d`) | Decision | Where |
|---|---|---|
| Melee pursuit across a river or cliff: detour through `Nav2D` instead of walking into the obstacle | **Taken** | `hybrid_sim.gd` `_step_squad` |
| Duel target choice: a foe across an obstacle scores +140 | **Taken** | `hybrid_sim.gd` `_pick_duel_target` |
| Routed Roman squad: goal becomes the Roman exit; its men do not rally in place; a fleeing Roman at the exit leaves the field | **Taken** | `hybrid_sim.gd` `_ai_tick`, `_try_rally_fighter`, `_step_squad` |
| HUD button styles made once, overrides only on a state change | **Taken** | `hybrid_hud.gd` `_style_btn` |
| A company with no squads (the hero alone): validation accepts it, the HUD hides the squad and order rows | **Taken** | `hybrid_encounter_adapter.gd` `validate_encounter`, `hybrid_hud.gd` |
| Roman fighter tagged with its campaign group (`roman_group_id`) | **Adapted** | V0.7's adapter pools Romans by role onto the ground's posts, so the tag is per man (`member_groups`), not per squad |
| `HybridEncounterAdapter.from_campaign_request` / `to_campaign_result` | **Left out** | They duplicate V0.7's `HybridCampaignAdapter`, which already carries ids, health, rank, kit, receipts and saves and is tested in the campaign. Two campaign paths into one battle would diverge. |
| `HybridMain` campaign signals (`encounter_finished`, `encounter_failed`, `returned`, `campaign_request`) | **Left out** | V0.7's `HybridMain._start_campaign`, `set_campaign` and `quit_requested` → `returned` already do this. |
| `allow_anytime_withdraw` | **Left out** | Same as V0.7's `campaign` flag (a campaign band may always break away). |
| Fighter `warrior_name`, `damage_dealt`, `xp_to_experience`, `build_encounter_summary`, the hero descriptor rewrite | **Left out** | Nothing in the campaign reads them. Rank to experience stays in the campaign adapter. V3.1 clamps the shield multiplier to ≥ 0.40; V0.7 does not need to (world_rules shields are 0.10–0.15). |
| Balanced Duel and Small Skirmish review scenarios, 2×2 picker, `F1 ?`, `--mode=` | **Left out** | Standalone review content, not the campaign. They live on Antigravity's branch and in its review exe. |
| `f879f43`: `qa_p2_investigate.gd`, `perf_scalability_v31.gd`, QA report | **Left out** | The three timeout cases are now regression tests in `test_hybrid_combat.gd`. The QA harness needs `build_encounter_summary`. |
| Trap and Mountain Pass balance proposals (QA report §2.5) | **Not applied** | Awaiting the owner's decision, as the brief says. |

### Conflict resolution

`e305f9d` and V0.7 both changed the same parts of `hybrid_sim.gd` (spawning campaign warriors, `Fighter` fields,
`_damage_fighter` with `dmg_mult` and `guard_mult`), `hybrid_main.gd` (campaign entry) and `hybrid_hud.gd`. In every
one of those places V0.7's version was kept and only the V3.1 behaviour above was added. The sim fixes touch code
V0.7 had left alone, so they went in as written. The one real overlap in behaviour was the Roman tally:

- **V0.7 defect, found through V3.1:** with two Roman groups of the same role (say two groups of legionaries), V0.7
  counted every legionary under the first group and topped the second up as "alive on the field". When all fell, the
  second group's dead came back to the campaign alive. V0.7.1 tags each Roman with his request group and counts by the
  tag. The total is asserted for each group.

## Checks (all run on this branch)

New regressions, each seen failing on the V0.7 code first:

| Test | On V0.7 | On V0.7.1 |
|---|---|---|
| O Vau, frontal, seed 527 ends before 240 s | 240 s (timeout) | 56.6 s |
| Mountain Pass, defensive line, seed 419 | 240 s | 53.6 s |
| Mountain Pass, defensive line, seed 1019 | 240 s | 37.7 s |
| A routed Roman squad heads for the exit; its men do not rally in place | fail | pass |
| Two Roman groups of one role keep their own dead, fled and standing | r2: 3 dead reported alive | pass |
| A company of one (the chief alone) fights and comes back in the result | refused ("no Lusitanian squads") | pass |

The three battle lengths match V3.1's own report exactly.

| Suite | Result |
|---|---|
| Campaign (`tests/campaign/run_tests.gd`) | 96/96 |
| `test_hybrid_combat` | 46/46 |
| `test_hybrid_combat` against the exported pack | 46/46 |
| `test_oxthraca_campaign` | 23/23 |
| `test_oxthraca_exploration` | 68/68 |
| `test_oxthraca_scenario` | 22/22 |
| `test_scenario_import` | 28/28 |
| `test_integration_2d` | 23/23 |
| `test_open_world_v03` | 57/57 |
| `test_sentinel_2d` | 33/33 |
| `test_sentinel_v2` | 17/17 |
| `test_landscape` | 0 errors |
| `npm test` (repo root, toolkit included) | 899/899 |
| Journey seed 49, O Vau route, `--fixed-fps 30` / free timing / rendered | 31/31, 31/31, 31/31 |
| Journey seed 49, Mountain Pass route, `--fixed-fps 30` / rendered | 10/10, 10/10 |

HUD cost, measured here (Mesa lavapipe, CPU; not a GTX 1060): `HybridHud.sync()` 12.2–12.7 ms per call on V0.7,
0.20–0.21 ms on V0.7.1 (`production/qa/evidence/open-world-v071/hud-sync-timing.txt`).

## The seed 49 journey

**O Vau route** (`-- --seed=49`): the V0.7 journey (Vau, recruit, trade, rumour, Oxthraca on foot, back, encounter,
battle on V3, consequences, F5/F9).

- With the V3.1 fixes the battle at O Vau changed. It is a victory in 16 s instead of 18 s, and Patrol 3 now has no
  survivors. In V0.7 its two survivors made the second encounter that the journey withdrew from.
- So the journey now does what a player would do instead: after the reload it opens the company panel and follows a
  Roman force seen on the map (Convoy 4).
- When the encounter card comes, the company panel closes (checked), and the band withdraws.
- 31 checks, 2981 frames.

**Mountain Pass route** (`-- --seed=49 --route=pass`):

- The company marches to a hill cell above Patrol 3's road, (26, 13).
- On the way it meets Patrol 2 and withdraws.
- It lies in ambush. Patrol 3 walks in: `emboscada`, "Ground: Mountain Pass".
- Fight on V3: a victory in 25 s, 13 warriors kept, promotions and +5 fame applied once.
- F5/F9 keep the receipt. 10 checks.

Seed 49's patrols cross hills in only one area, so the pass is rarely fought in normal play. See the geography
contract.

Footage at 1600×900 (Movie Maker, 30 fps): O Vau route 99 s, pass route 49 s. Stills, 960×540 copies and logs are in
`production/qa/evidence/open-world-v071/`.

## Geography (Astra)

`contracts/region_geography.v1.md`: what the campaign reads from `region.json`, the invariants a new geography must
keep, and the gates before it lands:

- site ids are save keys;
- `hills`/`mountain` picks the Mountain Pass;
- a new grid size needs a save version and a migration;
- the pass route's hill cell.

Astra's `art/sentinel-world-identity-v06` (`63168e5`) changes no data or geography and was not merged here. No map or
artwork was changed in this task.

## Windows exe

`SENTINEL-EaglesRoad-V0.7.1.exe`, 115,942,328 bytes, PE32+ x86-64 GUI, pack embedded, versions 0.7.1.0. Built from this
branch with the preset described in `OPEN-WORLD-V07.md`; the preset file is ignored by git, and only its version
strings changed. Its pack passes `test_hybrid_combat` (46/46) on Linux. It was **not** run on Windows.

## Remaining issues

- **Balance (owner decision).** V3.1's QA report shows Mountain Pass trap chaining as dominant (4 free traps, 10/10
  wins). Nothing was applied. The defect fixes do change battle outcomes (see the journey), without changing any value.
- **No Windows or GTX 1060 run from here.** V3.1's GTX 1060 figures are Antigravity's own. The HUD saving was measured
  here on CPU rendering only.
- **The end card's "panicked" counts panic events.** A Roman who panicked and then fell appears on both sides of
  "6 fallen / 1 panicked" for a patrol of 6. The campaign receives the conserved per-man counts. The wording is V3's
  and was left as is.
- **The Mountain Pass is rare in seed 49.** Only Patrol 3's hill road. It depends on Astra's coming geography.
- **The pass has no cart**, so column assaults stay at O Vau. The `oxthraca_ruins` battlefield is still pending.
- **Simulation cost grows with the square of the soldier count** (V3.1 report: 26 ms at 120 soldiers). Campaign battles
  so far have about 20–30.
- **The previous engine (O Vau only) stays as the fallback.** A wiped group's phase stays stuck in it, as in V0.7.
- From V0.7, unchanged:
  - Oxthraca is always in rain;
  - a visit quit midway loses its reads;
  - the `pt-PT` catalogue is not in parity;
  - `export_presets.cfg` is ignored by git;
  - the footage battles are driven by a script, so they do not show the game is fun.
