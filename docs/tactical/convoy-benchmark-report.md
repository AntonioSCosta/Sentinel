# Tactical benchmark — baseline report

Generated: 2026-11-30T20:19:27.481Z

## 1. Baseline verification

**Baseline adapter**

- Checkout: `C:\Users\joseb\OneDrive\Desktop\viriato-fps`
- Branch / HEAD: `tools/convoy-benchmark` / `2bdce55796db`
- Last change to `src/tactical/sim.js`: `287543d1545b` (2026-11-30T15:36:40Z)
- `sim.js` SHA-256: `377f338f1156e3111562545ca20bc22f51a11d90807ab657d2d38b44a77086e3`
- `data.js` / `combat.js` / `scenarios.js`: `c4ae2a0b1edc` / `b0b5867ba690` / `b00fd73dfe7e`
- `proto/session.js`: `b03692e41d4d`

### Accessible scenarios

| Scenario | Available | Field | Lusitanians | Romans | Roman AI | Detection | Cargo |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `legacy-patrol` | yes | 160 × 110 m | 14 | 8 | no | no | no |
| `prototype-ribeiro` | yes | 160 × 110 m | 15 | 13 | yes | yes | no |
| `prototype-ribeiro-exposed` | yes | 160 × 110 m | 15 | 13 | yes | yes | no |
| `o-vau` | yes | 240 × 180 m | 35 | 66 | yes | yes | no |
| `convoy-vau` | yes | 240 × 180 m | 35 | 66 | yes | yes | yes |

### O Vau (G1.5a)

- Available: **yes**. Field 240 × 180 m, 35 Lusitanians vs 66 Romans.
- This is the real O Vau scenario, separate from the legacy patrol and the M1.2 prototype.

## 2. Methodology

- Seeds: 1–500 (500 per strategy per scenario).
- Strategies: no-attack, full-ambush, concentrated-attack, early-retreat, delayed-retreat, destroy-cargo, selective-engagement.
- Scenarios: convoy-vau.
- Every strategy acts only through the simulator's `command()` path and only inspects `visibleEnemies()`; hidden enemy positions are not available to it.
- A run that throws or never reaches an outcome is recorded as `failed` or `incomplete` and is excluded from outcome and casualty statistics.
- Casualty accounting is checked per side: `start = alive + dead + fled + withdrawn + escaped`.
- A group is "stuck" when it has an active order (`atacar`, `mover`, `retirar`), is not engaged, and makes no progress for 20 s.
- Repeat, stress and same-version comparison are reported in section 9.

Command used for this report:

```
node tools/tactical-benchmark/index.mjs --seeds 500 --scenario convoy-vau --out production/qa/evidence/convoy-benchmark --json --csv --report docs/tactical/convoy-benchmark-report.md
```

## 3. Results

### G1.5b O Vau convoy (cargo raid)

- Kind: `g1.5b`
- Field: 240 × 180 m
- Sides: 35 Lusitanians / 66 Romans
- Groups: 7 Lusitanian / 10 Roman
- Capabilities: detection yes, Roman AI yes, cover yes, cargo yes

- G1.5b O Vau convoy: 3 carts with 6 bundles.
- Convoy commands: immobilise, pickup, destroy, drop.
- convoyResult() provides the G1.5b metrics contract.

#### Outcome distribution

| Strategy | Runs | Victories | Defeats | Retreats | Escaped | Timeout | Failed | Incomplete | Abnormal |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 500 | 0 | 0 | 500 | 0 | 0 | 0 | 0 | 0 |
| full-ambush | 500 | 0 | 380 | 120 | 0 | 0 | 0 | 0 | 0 |
| concentrated-attack | 500 | 0 | 379 | 121 | 0 | 0 | 0 | 0 | 0 |
| early-retreat | 500 | 0 | 0 | 500 | 0 | 0 | 0 | 0 | 0 |
| delayed-retreat | 500 | 0 | 0 | 500 | 0 | 0 | 0 | 0 | 0 |
| destroy-cargo | 500 | 8 | 0 | 492 | 0 | 0 | 0 | 0 | 0 |
| selective-engagement | 500 | 7 | 0 | 493 | 0 | 0 | 0 | 0 | 0 |

#### Casualties, ratios and duration

| Strategy | Friendly dead mean | median | p90 | Enemy dead mean | median | p90 | Friendly ratio | Enemy ratio | Duration mean | median |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0% | 0.0% | 102.6 | 102.6 |
| full-ambush | 28.4 | 29.0 | 30.1 | 10.7 | 9.0 | 19.0 | 81.2% | 16.3% | 180.1 | 169.3 |
| concentrated-attack | 28.4 | 29.0 | 30.1 | 10.7 | 9.0 | 19.0 | 81.2% | 16.3% | 180.2 | 169.3 |
| early-retreat | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0% | 0.0% | 42.6 | 42.6 |
| delayed-retreat | 0.7 | 1.0 | 1.0 | 0.0 | 0.0 | 0.0 | 2.0% | 0.0% | 130.0 | 129.5 |
| destroy-cargo | 22.3 | 25.0 | 28.0 | 2.3 | 2.0 | 6.0 | 63.6% | 3.5% | 208.6 | 212.1 |
| selective-engagement | 22.3 | 25.0 | 28.0 | 2.3 | 2.0 | 6.0 | 63.7% | 3.5% | 208.7 | 212.1 |

#### Distributions (percentiles)

| Strategy | Friendly p10 / p50 / p90 | Enemy p10 / p50 / p90 | Duration p10 / p50 / p90 |
| --- | --- | --- | --- |
| no-attack | 0.0 / 0.0 / 0.0 | 0.0 / 0.0 / 0.0 | 102.6 / 102.6 / 102.6 |
| full-ambush | 26.0 / 29.0 / 30.1 | 6.0 / 9.0 / 19.0 | 148.6 / 169.3 / 229.0 |
| concentrated-attack | 26.0 / 29.0 / 30.1 | 6.0 / 9.0 / 19.0 | 148.6 / 169.3 / 229.1 |
| early-retreat | 0.0 / 0.0 / 0.0 | 0.0 / 0.0 / 0.0 | 42.6 / 42.6 / 42.6 |
| delayed-retreat | 0.0 / 1.0 / 1.0 | 0.0 / 0.0 / 0.0 | 123.5 / 129.5 / 135.4 |
| destroy-cargo | 13.0 / 25.0 / 28.0 | 0.0 / 2.0 / 6.0 | 197.6 / 212.1 / 217.6 |
| selective-engagement | 13.0 / 25.0 / 28.0 | 0.0 / 2.0 / 6.0 | 197.6 / 212.1 / 217.6 |

#### Withdrawals, stuck groups and timing

| Strategy | Withdrawal rate | Orderly share | Stuck groups | Battles with stuck | First engagement (median) | First detection (median) | Detection available | Roman reactions |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 100.0% | 100.0% | 3719 | 500 | — | 60.5 | yes | 17654 |
| full-ambush | 24.0% | 16.3% | 218 | 172 | 63.4 | — | yes | 33921 |
| concentrated-attack | 24.2% | 16.4% | 219 | 173 | 63.4 | — | yes | 33943 |
| early-retreat | 100.0% | 100.0% | 0 | 0 | — | — | yes | 10810 |
| delayed-retreat | 100.0% | 100.0% | 2478 | 500 | 86.0 | — | yes | 20592 |
| destroy-cargo | 100.0% | 79.2% | 1423 | 486 | 85.5 | — | yes | 40559 |
| selective-engagement | 100.0% | 79.2% | 1422 | 486 | 85.5 | — | yes | 40670 |

#### Strategy command audit

| Strategy | Orders | Refused | Refusal rate | Signal at (median) | Attack orders | Attack targets | Retreat orders |
| --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 500 | 0 | 0.0% | — | 0 | — | 0 |
| full-ambush | 5312591 | 1731110 | 32.6% | 56.9 | 1261958 | escolta1, escolta2, escolta3, exploradores, hastados, retaguarda, vanguarda, velites, velites2 | 0 |
| concentrated-attack | 1263529 | 632 | 0.1% | 56.9 | 1262213 | escolta1, escolta2, escolta3, exploradores, hastados, retaguarda, vanguarda, velites, velites2 | 0 |
| early-retreat | 1000 | 0 | 0.0% | 0.0 | 0 | — | 0 |
| delayed-retreat | 451000 | 168704 | 37.4% | 56.9 | 0 | — | 0 |
| destroy-cargo | 3601000 | 1207606 | 33.5% | 56.9 | 0 | — | 0 |
| selective-engagement | 4201000 | 1368590 | 32.6% | 56.9 | 0 | — | 0 |

#### Best and worst seeds

| Strategy | Best seeds (seed: enemy dead − friendly dead) | Worst seeds |
| --- | --- | --- |
| no-attack | 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 | 500: 0, 499: 0, 498: 0, 497: 0, 496: 0 |
| full-ambush | 39: 2, 408: 1, 471: 1, 24: 0, 312: 0 | 444: -27, 361: -27, 74: -27, 70: -26, 492: -25 |
| concentrated-attack | 39: 2, 408: 1, 471: 1, 24: 0, 312: 0 | 444: -27, 361: -27, 74: -27, 70: -26, 492: -25 |
| early-retreat | 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 | 500: 0, 499: 0, 498: 0, 497: 0, 496: 0 |
| delayed-retreat | 1: 0, 6: 0, 9: 0, 12: 0, 15: 0 | 500: -1, 499: -1, 498: -1, 497: -1, 496: -1 |
| destroy-cargo | 109: -7, 170: -8, 178: -8, 232: -8, 33: -12 | 446: -29, 199: -29, 433: -28, 309: -28, 212: -28 |
| selective-engagement | 109: -7, 170: -8, 178: -8, 232: -8, 33: -12 | 446: -29, 199: -29, 433: -28, 309: -28, 212: -28 |

## 4. Automated strategy audit

All strategies use the same command restrictions as a human player. They never read hidden enemy groups, never push signals directly, and never mutate the battle state. The table above records the orders actually issued and refused.

### no-attack — No attack

- Intent: Never signal; convoy passes.
- Commands: none
- Weaknesses:
  - Control.

### full-ambush — Full engagement

- Intent: Signal, fight escorts, capture all visible cargo, withdraw.
- Commands: signal + attack + convoy
- Weaknesses:
  - Commits all groups; no withdrawal threshold.

### concentrated-attack — Concentrated attack

- Intent: All groups on largest escort; ignore cargo.
- Commands: signal + attack
- Weaknesses:
  - No cargo gain.

### early-retreat — Early retreat

- Intent: Signal and leave immediately.
- Commands: signal + retreat
- Weaknesses:
  - Baseline bloodless withdrawal.

### delayed-retreat — Delayed retreat

- Intent: Engage 30 s, then withdraw.
- Commands: signal + attack + convoy + retreat
- Weaknesses:
  - Fixed delay.

### selective-engagement — Selective engagement

- Intent: Capture one cart/bundle then withdraw.
- Commands: signal + convoy (one)
- Weaknesses:
  - Leaves most cargo.

### destroy-cargo — Destroy cargo

- Intent: Destroy visible cargo, withdraw.
- Commands: signal + convoy (destroy)
- Weaknesses:
  - No resource gain.


## 5. Anomalies

- Failed runs: 0
- Incomplete runs: 0
- Abnormal outcomes: 0
- Accounting failures: 0
- Timeouts (`tempo`): 0
- Runs with at least one stuck group: 2317

**Stuck groups** — 2317 runs, aggregated by group and order

- `lusitanos/aguias (retirar)`: 1474 occurrences, longest 181.5 s without progress
- `lusitanos/ursos (retirar)`: 1002 occurrences, longest 91.5 s without progress
- `lusitanos/corvos (retirar)`: 1000 occurrences, longest 91.5 s without progress
- `lusitanos/linces (retirar)`: 1000 occurrences, longest 91.5 s without progress
- `romanos/escolta2 (mover)`: 703 occurrences, longest 40.5 s without progress
- `lusitanos/javalis (retirar)`: 690 occurrences, longest 91.5 s without progress
- `lusitanos/fundeiros (retirar)`: 644 occurrences, longest 80.9 s without progress
- `romanos/escolta1 (mover)`: 602 occurrences, longest 40.5 s without progress
- `lusitanos/lobos (retirar)`: 500 occurrences, longest 60.0 s without progress
- `romanos/hastados (mover)`: 374 occurrences, longest 30.0 s without progress
- `romanos/velites (retirar)`: 358 occurrences, longest 62.5 s without progress
- `romanos/vanguarda (mover)`: 290 occurrences, longest 26.0 s without progress
- `romanos/velites (atacar)`: 244 occurrences, longest 65.2 s without progress
- `romanos/velites (mover)`: 184 occurrences, longest 74.4 s without progress
- `romanos/batedores (retirar)`: 144 occurrences, longest 20.0 s without progress

Examples:
- `convoy-vau` seed 1 / no-attack: lobos (retirar, 60.0 s), javalis (retirar, 60.0 s), corvos (retirar, 60.0 s), ursos (retirar, 60.0 s), linces (retirar, 60.0 s), fundeiros (retirar, 60.0 s), aguias (retirar, 60.0 s), batedores (retirar, 20.0 s), hastados (mover, 29.5 s)
- `convoy-vau` seed 2 / no-attack: lobos (retirar, 60.0 s), javalis (retirar, 60.0 s), corvos (retirar, 60.0 s), ursos (retirar, 60.0 s), linces (retirar, 60.0 s), fundeiros (retirar, 60.0 s), aguias (retirar, 60.0 s)
- `convoy-vau` seed 3 / no-attack: lobos (retirar, 60.0 s), javalis (retirar, 60.0 s), corvos (retirar, 60.0 s), ursos (retirar, 60.0 s), linces (retirar, 60.0 s), fundeiros (retirar, 60.0 s), aguias (retirar, 60.0 s)
- `convoy-vau` seed 4 / no-attack: lobos (retirar, 60.0 s), javalis (retirar, 60.0 s), corvos (retirar, 60.0 s), ursos (retirar, 60.0 s), linces (retirar, 60.0 s), fundeiros (retirar, 60.0 s), aguias (retirar, 60.0 s)
- `convoy-vau` seed 5 / no-attack: lobos (retirar, 60.0 s), javalis (retirar, 60.0 s), corvos (retirar, 60.0 s), ursos (retirar, 60.0 s), linces (retirar, 60.0 s), fundeiros (retirar, 60.0 s), aguias (retirar, 60.0 s)
- … and 2312 more runs


## 6. Suspected balance signals (diagnostic only)

### G1.5b O Vau convoy (cargo raid)

- `no-attack`: 0.0% victories, 0.0 friendly dead on average. This is the cost of doing nothing in this scenario.
- `full-ambush`: 0.0% victories, 28.4 friendly and 10.7 enemy dead on average.
- `concentrated-attack`: 0.0% victories, 28.4 friendly and 10.7 enemy dead on average.
- `selective-engagement`: 1.4% victories, 22.3 friendly and 2.3 enemy dead on average; it is a screen-clearing plan, not a battle-winning one.
- `early-retreat`: 100.0% retreats, 0.0 friendly dead on average.

These are diagnostic signals from six scripted plans on a fixed seed range. They are not a balance verdict and no combat value was changed.


## 7. Limitations

### Baseline scope

- The accessible baseline includes the legacy patrol (`src/tactical/scenarios.js`, 160 × 110 m, 14 Lusitanians vs 8 Romans), the M1.2 prototype (`src/tactical/proto/session.js`, 160 × 110 m, 15 vs 13) and G1.5a O Vau (240 × 180 m, 35 Lusitanians vs 66 Romans).
- G1.5b convoy is implemented on the Vau field: 3 carts, 6 bundles.
- The legacy patrol has no Roman detection, reaction or AI. Detection and reaction metrics are reported as `unavailable`, never as zero.
- The M1.2 prototype uses the provisional Roman stub (`proto/roman-stub.js`), not the final tactical AI.

### Benchmark scope

- The six strategies are scripted, with fixed kill-zone triggers and fixed retreat delays. They are comparable with each other, not with a skilled human player.
- The seed range is a sample; results are deterministic for the listed seeds but not a proof about all seeds.
- Wall time and RSS come from Node.js, not from a browser, GPU or Steam Deck. They are useful for relative comparisons only.
- The legacy scenario has no terrain cover or line-of-sight model; the prototype uses the hand-drawn M1.2 field.
- Cargo and convoy metrics are measurable on the convoy-vau scenario via the G1.5b interface.

## 8. G1.5b compatibility

### Interface

| Field | Meaning |
| --- | --- |
| `version` | integer (1) |
| `available` | boolean |
| `cargoExtracted` | non-negative integer — cargo taken by the band |
| `cargoDestroyed` | non-negative integer — cargo destroyed in the fighting |
| `cargoDelivered` | non-negative integer — cargo that reached the Roman destination |
| `cargoUnclaimed` | non-negative integer — cargo left on the field |
| `convoyDelaySeconds` | non-negative number — delay imposed on the convoy |
| `orderlyWithdrawals` | { groups: non-negative integer, men: non-negative integer } |
| `tacticalSuccessGrade` | decisive | clear | marginal | failure | unknown |
| `cargo` | [{ id: string, initial: non-negative integer, disposition: captured|escaped|destroyed|unclaimed }] |
| `objective` | { code: string, targetRef?: string, achieved: boolean } (optional) |
| `source` | { contractVersion, encounterId, rulesetId } (optional) |
| `reason` | string — required when available is false |

### Current availability

`readConvoyMetrics()` returns `available: false`: The accessible tactical simulator has no cargo, convoy or delivery model. G1.5b metrics are defined but cannot be measured until a convoy scenario exists.

### Mapping from the M3 battle → campaign contract

- `cargo[].disposition`: `captured` → `cargoExtracted`; `escaped` → `cargoDelivered`; `destroyed` → `cargoDestroyed`; `unclaimed` → `cargoUnclaimed`.
- `groups[].withdrawn` → `orderlyWithdrawals` (groups with a positive `withdrawn` count; men summed).
- `ticksElapsed × DT` is used as `convoyDelaySeconds` only when the contract does not provide an explicit delay.
- `objectiveEvidence[0]` → `objective` (`code`, optional `targetRef`, `achieved`).
- `outcome` → provisional `tacticalSuccessGrade` (`decisive`, `clear`, `marginal`, `failure`, `unknown`). The mapping is documented in `g15b.mjs` and is not a balance judgement.

### Coordination with the Codex design proposal

- The field names follow the existing M3 contract (`cargo`, `objectiveEvidence`, `groups[].withdrawn`) rather than inventing a parallel vocabulary.
- The campaign design already treats `assaltos a colunas` as `comboios`; the G1.5b scenario should reuse that encounter type and the M3 cargo manifest.
- No convoy mechanics, cargo spawning, escort AI or delivery rules are implemented here. The interface is ready for the G1.5b implementation to fill.

## 9. Reproducibility and validation

- Result fingerprint (SHA-256): `435d55cd8c316c724117de4fbef9967acae57b9ea923cf97016a8eb3bc5dde87`.
- Wall time: 1434406 ms for 3500 runs (2.4 runs/s).
- RSS before / after / peak: 50.7 / 249.6 / 306.4 MiB.
- Benchmark tests: `node --test tests/tactical-benchmark.test.mjs`.
- Full regression: `node --test tests/*.test.mjs` (the `map-assets` test needs the optional `meshoptimizer` package, which is absent in this environment).
- Smoke: `node tools/smoke.mjs`.

