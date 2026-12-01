# Tactical benchmark ÔÇö baseline report

Generated: 2026-11-30T00:23:13.922Z

## 1. Baseline verification

**Baseline adapter**

- Checkout: `C:\Users\joseb\OneDrive\Desktop\viriato-fps-g15a`
- Branch / HEAD: `tools/tactical-benchmark-g1.5a` / `268488eee35e`
- Last change to `src/tactical/sim.js`: `13a7a878e8a3` (2026-11-29T23:02:11Z)
- `sim.js` SHA-256: `415b07dc0fd4521ccf85c19a176e34adf06c72604bb86b62e64b567cc273f964`
- `data.js` / `combat.js` / `scenarios.js`: `c4ae2a0b1edc` / `b0b5867ba690` / `b00fd73dfe7e`
- `proto/session.js`: `360a3641071f`

### Accessible scenarios

| Scenario | Available | Field | Lusitanians | Romans | Roman AI | Detection | Cargo |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `legacy-patrol` | yes | 160 ├ù 110 m | 14 | 8 | no | no | no |
| `prototype-ribeiro` | yes | 160 ├ù 110 m | 15 | 13 | yes | yes | no |
| `prototype-ribeiro-exposed` | yes | 160 ├ù 110 m | 15 | 13 | yes | yes | no |
| `o-vau` | yes | 240 ├ù 180 m | 35 | 66 | yes | yes | no |

### O Vau (G1.5a)

- Available: **yes** (G1.5a.1 checkpoint). Field 240 ├ù 180 m, 35 Lusitanians vs 66 Romans, 7 + 10 groups.
- Capabilities: terrain, cover, line of sight, Roman scouts and horn alerts, tactical withdrawal, detection.
- This is the real O Vau scenario, separate from the legacy patrol and the M1.2 prototype.

## 2. Methodology

- Seeds: 1ÔÇô500 (500 per strategy per scenario).
- Strategies: no-attack, full-ambush, concentrated-attack, early-retreat, delayed-retreat, selective-engagement.
- Scenarios: o-vau.
- Every strategy acts only through the simulator's `command()` path and only inspects `visibleEnemies()`; hidden enemy positions are not available to it.
- A run that throws or never reaches an outcome is recorded as `failed` or `incomplete` and is excluded from outcome and casualty statistics.
- Casualty accounting is checked per side: `start = alive + dead + fled + withdrawn + escaped`.
- A group is "stuck" when it has an active order (`atacar`, `mover`, `retirar`), is not engaged, and makes no progress for 20 s.
- Repeat, stress and same-version comparison are reported in section 9.

Command used for this report:

```
node tools/tactical-benchmark/index.mjs --seeds 500 --scenario o-vau --out production\qa\evidence\tactical-benchmark-o-vau --json --csv --report docs\tactical\tactical-benchmark-o-vau.md
```

## 3. Results

### G1.5a O Vau ÔÇö guerrilla ambush (240 ├ù 180 m)

- Kind: `g1.5a`
- Field: 240 ├ù 180 m
- Sides: 35 Lusitanians / 66 Romans
- Groups: 7 Lusitanian / 10 Roman
- Capabilities: detection yes, Roman AI yes, cover yes, cargo no

- G1.5a O Vau: 7 band groups (35 men) ambush a Roman column of 10 groups (66 men) on a 240 ├ù 180 m valley with terrain, concealment and scouts.
- Roman scouts and horn alerts are part of the simulation; detection metrics are available.
- Cargo/convoy mechanics are NOT part of O Vau; the G1.5b interface stays optional and unavailable here.

#### Outcome distribution

| Strategy | Runs | Victories | Defeats | Retreats | Escaped | Timeout | Failed | Incomplete | Abnormal |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 500 | 0 | 0 | 0 | 144 | 356 | 0 | 0 | 0 |
| full-ambush | 500 | 0 | 500 | 0 | 0 | 0 | 0 | 0 | 0 |
| concentrated-attack | 500 | 0 | 500 | 0 | 0 | 0 | 0 | 0 | 0 |
| early-retreat | 500 | 0 | 0 | 500 | 0 | 0 | 0 | 0 | 0 |
| delayed-retreat | 500 | 0 | 0 | 500 | 0 | 0 | 0 | 0 | 0 |
| selective-engagement | 500 | 0 | 500 | 0 | 0 | 0 | 0 | 0 | 0 |

#### Casualties, ratios and duration

| Strategy | Friendly dead mean | median | p90 | Enemy dead mean | median | p90 | Friendly ratio | Enemy ratio | Duration mean | median |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0% | 0.0% | 516.2 | 600.0 |
| full-ambush | 28.6 | 28.0 | 30.0 | 24.8 | 24.0 | 29.0 | 81.7% | 37.6% | 191.9 | 189.7 |
| concentrated-attack | 28.7 | 29.0 | 30.0 | 10.5 | 10.0 | 17.0 | 82.0% | 15.9% | 170.4 | 163.7 |
| early-retreat | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0% | 0.0% | 41.0 | 41.0 |
| delayed-retreat | 0.5 | 0.0 | 2.0 | 0.0 | 0.0 | 0.0 | 1.3% | 0.0% | 106.3 | 105.9 |
| selective-engagement | 19.5 | 21.0 | 24.0 | 13.0 | 13.0 | 14.0 | 55.8% | 19.7% | 188.0 | 189.0 |

#### Distributions (percentiles)

| Strategy | Friendly p10 / p50 / p90 | Enemy p10 / p50 / p90 | Duration p10 / p50 / p90 |
| --- | --- | --- | --- |
| no-attack | 0.0 / 0.0 / 0.0 | 0.0 / 0.0 / 0.0 | 309.2 / 600.0 / 600.0 |
| full-ambush | 28.0 / 28.0 / 30.0 | 21.0 / 24.0 / 29.0 | 175.7 / 189.7 / 209.4 |
| concentrated-attack | 28.0 / 29.0 / 30.0 | 6.0 / 10.0 / 17.0 | 150.6 / 163.7 / 194.9 |
| early-retreat | 0.0 / 0.0 / 0.0 | 0.0 / 0.0 / 0.0 | 41.0 / 41.0 / 41.0 |
| delayed-retreat | 0.0 / 0.0 / 2.0 | 0.0 / 0.0 / 0.0 | 101.3 / 105.9 / 110.2 |
| selective-engagement | 12.0 / 21.0 / 24.0 | 11.0 / 13.0 / 14.0 | 164.4 / 189.0 / 206.0 |

#### Withdrawals, stuck groups and timing

| Strategy | Withdrawal rate | Orderly share | Stuck groups | Battles with stuck | First engagement (median) | First detection (median) | Detection available | Roman reactions |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 0.0% | ÔÇö | 1092 | 356 | ÔÇö | ÔÇö | yes | 0 |
| full-ambush | 0.0% | 0.0% | 1084 | 500 | 63.4 | ÔÇö | yes | 30341 |
| concentrated-attack | 0.0% | 0.0% | 378 | 315 | 63.4 | ÔÇö | yes | 31523 |
| early-retreat | 100.0% | 100.0% | 0 | 0 | ÔÇö | ÔÇö | yes | 8144 |
| delayed-retreat | 100.0% | 100.0% | 0 | 0 | 63.4 | ÔÇö | yes | 17842 |
| selective-engagement | 100.0% | 83.2% | 617 | 500 | 65.3 | ÔÇö | yes | 32080 |

#### Strategy command audit

| Strategy | Orders | Refused | Refusal rate | Signal at (median) | Attack orders | Attack targets | Retreat orders |
| --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 0 | 0 | ÔÇö | ÔÇö | 0 | ÔÇö | 0 |
| full-ambush | 11318 | 0 | 0.0% | 56.9 | 10818 | batedores, escolta1, escolta2, escolta3, exploradores, hastados, retaguarda, vanguarda, velites, velites2 | 0 |
| concentrated-attack | 10982 | 0 | 0.0% | 56.9 | 10482 | escolta1, escolta2, escolta3, hastados, retaguarda, vanguarda, velites, velites2 | 0 |
| early-retreat | 4000 | 0 | 0.0% | 0.0 | 0 | ÔÇö | 3500 |
| delayed-retreat | 7500 | 0 | 0.0% | 56.9 | 3500 | batedores, exploradores, vanguarda | 3500 |
| selective-engagement | 8225 | 0 | 0.0% | 56.9 | 6022 | batedores, exploradores, velites, velites2 | 1703 |

#### Best and worst seeds

| Strategy | Best seeds (seed: enemy dead ÔêÆ friendly dead) | Worst seeds |
| --- | --- | --- |
| no-attack | 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 | 500: 0, 499: 0, 498: 0, 497: 0, 496: 0 |
| full-ambush | 221: 5, 274: 5, 475: 5, 493: 5, 87: 4 | 88: -13, 265: -12, 256: -12, 461: -11, 455: -11 |
| concentrated-attack | 436: -4, 45: -5, 185: -6, 385: -6, 85: -7 | 470: -25, 450: -25, 428: -25, 338: -25, 285: -25 |
| early-retreat | 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 | 500: 0, 499: 0, 498: 0, 497: 0, 496: 0 |
| delayed-retreat | 2: 0, 3: 0, 4: 0, 5: 0, 7: 0 | 494: -2, 491: -2, 479: -2, 474: -2, 472: -2 |
| selective-engagement | 18: 3, 37: 3, 63: 3, 124: 3, 289: 3 | 492: -12, 215: -12, 496: -11, 491: -11, 477: -11 |

## 4. Automated strategy audit

All strategies use the same command restrictions as a human player. They never read hidden enemy groups, never push signals directly, and never mutate the battle state. The table above records the orders actually issued and refused.

### no-attack ÔÇö No attack

- Intent: Never signal and never attack; measure what the unopposed column does.
- Commands: none
- Weaknesses:
  - Not a plausible player plan; it is a control for the cost of doing nothing.
  - In the hidden scenarios the band stays concealed, so the column simply leaves.

### full-ambush ÔÇö Full ambush

- Intent: Signal in the kill zone, send warriors at the legionaries and slingers at the velites, retarget every 2 s.
- Commands: signal + attack + retarget
- Weaknesses:
  - Fixed trigger at the scenario kill zone; a human can read the column order and choose a better moment.
  - No withdrawal threshold: it fights until the battle ends.
  - Retargets only unengaged groups; it does not pull a group out of a losing melee.

### concentrated-attack ÔÇö Concentrated attack

- Intent: Signal in the kill zone and put every group on the largest visible Roman group.
- Commands: signal + attack + retarget
- Weaknesses:
  - Ignores the ranged screen and exposes the band to velite darts.
  - No flanking or reserve; all groups commit to the same target.

### early-retreat ÔÇö Early retreat

- Intent: Signal immediately and leave before contact.
- Commands: signal + retreat
- Weaknesses:
  - Wastes the surprise of the signal.
  - Does not test the Roman reaction; it is a baseline for a bloodless withdrawal.

### delayed-retreat ÔÇö Delayed retreat

- Intent: Signal and attack in the kill zone, then withdraw after 8 s of contact.
- Commands: signal + attack + retreat
- Weaknesses:
  - The 8 s delay is fixed, not adapted to casualties or morale.
  - A group already routing cannot be saved by the retreat order.

### selective-engagement ÔÇö Selective engagement

- Intent: Signal in the kill zone, attack only the velites with the warriors, keep the slingers back, then withdraw when the screen is gone.
- Commands: signal + attack (velites only) + retreat
- Weaknesses:
  - Once the velites are gone it disengages instead of exploiting the gap.
  - The slingers hold and do not reposition; they can be caught by legionaries.
  - It never attacks the legionaries, so it cannot win a battle on its own.


## 5. Anomalies

- Failed runs: 0
- Incomplete runs: 0
- Abnormal outcomes: 0
- Accounting failures: 0
- Timeouts (`tempo`): 356
- Runs with at least one stuck group: 1671

**Stuck groups** ÔÇö 1671 runs, aggregated by group and order

- `romanos/escolta2 (mover)`: 819 occurrences, longest 40.5 s without progress
- `romanos/escolta1 (mover)`: 812 occurrences, longest 40.5 s without progress
- `romanos/retaguarda (mover)`: 393 occurrences, longest 40.5 s without progress
- `romanos/velites (retirar)`: 274 occurrences, longest 38.5 s without progress
- `romanos/velites2 (mover)`: 241 occurrences, longest 47.0 s without progress
- `romanos/escolta3 (mover)`: 222 occurrences, longest 40.5 s without progress
- `lusitanos/corvos (atacar)`: 199 occurrences, longest 20.0 s without progress
- `lusitanos/javalis (atacar)`: 152 occurrences, longest 20.1 s without progress
- `romanos/escolta2 (atacar)`: 30 occurrences, longest 20.0 s without progress
- `romanos/hastados (mover)`: 14 occurrences, longest 40.5 s without progress
- `lusitanos/aguias (atacar)`: 6 occurrences, longest 20.1 s without progress
- `romanos/velites (mover)`: 3 occurrences, longest 46.5 s without progress
- `romanos/retaguarda (atacar)`: 3 occurrences, longest 20.0 s without progress
- `romanos/escolta1 (atacar)`: 2 occurrences, longest 20.0 s without progress
- `romanos/escolta3 (atacar)`: 1 occurrences, longest 20.0 s without progress

Examples:
- `o-vau` seed 2 / no-attack: retaguarda (mover, 20.0 s), escolta2 (mover, 20.0 s)
- `o-vau` seed 3 / no-attack: escolta2 (mover, 20.0 s), velites2 (mover, 20.0 s), retaguarda (mover, 20.0 s), escolta3 (mover, 20.0 s)
- `o-vau` seed 4 / no-attack: retaguarda (mover, 20.0 s), escolta2 (mover, 20.0 s)
- `o-vau` seed 5 / no-attack: retaguarda (mover, 20.0 s), escolta2 (mover, 20.0 s)
- `o-vau` seed 7 / no-attack: retaguarda (mover, 20.0 s), escolta2 (mover, 20.0 s)
- ÔÇª and 1666 more runs


## 6. Suspected balance signals (diagnostic only)

### G1.5a O Vau ÔÇö guerrilla ambush (240 ├ù 180 m)

- `no-attack`: 0.0% victories, 0.0 friendly dead on average. This is the cost of doing nothing in this scenario.
- `full-ambush`: 0.0% victories, 28.6 friendly and 24.8 enemy dead on average.
- `concentrated-attack`: 0.0% victories, 28.7 friendly and 10.5 enemy dead on average.
- `selective-engagement`: 0.0% victories, 19.5 friendly and 13.0 enemy dead on average; it is a screen-clearing plan, not a battle-winning one.
- `early-retreat`: 100.0% retreats, 0.0 friendly dead on average.

These are diagnostic signals from six scripted plans on a fixed seed range. They are not a balance verdict and no combat value was changed.


## 7. Limitations

### Baseline scope

- The accessible baseline is the legacy patrol (`src/tactical/scenarios.js`, 160 ├ù 110 m, 14 Lusitanians vs 8 Romans) and the M1.2 prototype (`src/tactical/proto/session.js`, 160 ├ù 110 m, 15 vs 13).
- **G1.5a O Vau (240 ├ù 180 m, 35 Lusitanians vs 66 Romans) is not implemented in any accessible checkout.** No result in this report is a G1.5a result and no compatibility is claimed.
- The legacy patrol has no Roman detection, reaction or AI. Detection and reaction metrics are reported as `unavailable`, never as zero.
- The M1.2 prototype uses the provisional Roman stub (`proto/roman-stub.js`), not the final tactical AI.

### Benchmark scope

- The six strategies are scripted, with fixed kill-zone triggers and fixed retreat delays. They are comparable with each other, not with a skilled human player.
- The seed range is a sample; results are deterministic for the listed seeds but not a proof about all seeds.
- Wall time and RSS come from Node.js, not from a browser, GPU or Steam Deck. They are useful for relative comparisons only.
- The legacy scenario has no terrain cover or line-of-sight model; the prototype uses the hand-drawn M1.2 field.
- Cargo, convoy objectives and tactical success grades are defined in the G1.5b interface but cannot be measured yet.

## 8. G1.5b compatibility

### Interface

| Field | Meaning |
| --- | --- |
| `version` | integer (1) |
| `available` | boolean |
| `cargoExtracted` | non-negative integer ÔÇö cargo taken by the band |
| `cargoDestroyed` | non-negative integer ÔÇö cargo destroyed in the fighting |
| `cargoDelivered` | non-negative integer ÔÇö cargo that reached the Roman destination |
| `cargoUnclaimed` | non-negative integer ÔÇö cargo left on the field |
| `convoyDelaySeconds` | non-negative number ÔÇö delay imposed on the convoy |
| `orderlyWithdrawals` | { groups: non-negative integer, men: non-negative integer } |
| `tacticalSuccessGrade` | decisive | clear | marginal | failure | unknown |
| `cargo` | [{ id: string, initial: non-negative integer, disposition: captured|escaped|destroyed|unclaimed }] |
| `objective` | { code: string, targetRef?: string, achieved: boolean } (optional) |
| `source` | { contractVersion, encounterId, rulesetId } (optional) |
| `reason` | string ÔÇö required when available is false |

### Current availability

`readConvoyMetrics()` returns `available: false`: The accessible tactical simulator has no cargo, convoy or delivery model. G1.5b metrics are defined but cannot be measured until a convoy scenario exists.

### Mapping from the M3 battle ÔåÆ campaign contract

- `cargo[].disposition`: `captured` ÔåÆ `cargoExtracted`; `escaped` ÔåÆ `cargoDelivered`; `destroyed` ÔåÆ `cargoDestroyed`; `unclaimed` ÔåÆ `cargoUnclaimed`.
- `groups[].withdrawn` ÔåÆ `orderlyWithdrawals` (groups with a positive `withdrawn` count; men summed).
- `ticksElapsed ├ù DT` is used as `convoyDelaySeconds` only when the contract does not provide an explicit delay.
- `objectiveEvidence[0]` ÔåÆ `objective` (`code`, optional `targetRef`, `achieved`).
- `outcome` ÔåÆ provisional `tacticalSuccessGrade` (`decisive`, `clear`, `marginal`, `failure`, `unknown`). The mapping is documented in `g15b.mjs` and is not a balance judgement.

### Coordination with the Codex design proposal

- The field names follow the existing M3 contract (`cargo`, `objectiveEvidence`, `groups[].withdrawn`) rather than inventing a parallel vocabulary.
- The campaign design already treats `assaltos a colunas` as `comboios`; the G1.5b scenario should reuse that encounter type and the M3 cargo manifest.
- No convoy mechanics, cargo spawning, escort AI or delivery rules are implemented here. The interface is ready for the G1.5b implementation to fill.

## 9. Reproducibility and validation

- Result fingerprint (SHA-256): `183bb2eea375a8ad887000d4668612dccc3fae2bfb9ac9c7516313d97fbb31dd`.
- Wall time: 489667 ms for 3000 runs (6.1 runs/s).
- RSS before / after / peak: 53.6 / 174.9 / 174.9 MiB.
- Benchmark tests: `node --test tests/tactical-benchmark.test.mjs`.
- Full regression: `node --test tests/*.test.mjs` (the `map-assets` test needs the optional `meshoptimizer` package, which is absent in this environment).
- Smoke: `node tools/smoke.mjs`.

