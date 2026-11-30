# Tactical benchmark — baseline report

Generated: 2026-11-29T23:55:02.377Z

## 1. Baseline verification

**Baseline adapter**

- Checkout: `C:\Users\joseb\OneDrive\Desktop\viriato-fps`
- Branch / HEAD: `tools/tactical-benchmark` / `52bffb4107f9`
- Last change to `src/tactical/sim.js`: `cd40634becb4` (2026-11-22T19:47:06Z)
- `sim.js` SHA-256: `d36e0082e45ddaaeaefba6a8d1dd7111a514aef9574722cbf6a7b30da64b65ce`
- `data.js` / `combat.js` / `scenarios.js`: `1a5a9c5b4d20` / `b0b5867ba690` / `b00fd73dfe7e`
- `proto/session.js`: `334534313eaf`

**Comparison adapter**

- Checkout: `C:\Users\joseb\OneDrive\Desktop\viriato-fps`
- Branch / HEAD: `tools/tactical-benchmark` / `52bffb4107f9`
- Last change to `src/tactical/sim.js`: `cd40634becb4` (2026-11-22T19:47:06Z)
- `sim.js` SHA-256: `d36e0082e45ddaaeaefba6a8d1dd7111a514aef9574722cbf6a7b30da64b65ce`
- `data.js` / `combat.js` / `scenarios.js`: `1a5a9c5b4d20` / `b0b5867ba690` / `b00fd73dfe7e`
- `proto/session.js`: `334534313eaf`

### Accessible scenarios

| Scenario | Available | Field | Lusitanians | Romans | Roman AI | Detection | Cargo |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `legacy-patrol` | yes | 160 × 110 m | 14 | 8 | no | no | no |
| `prototype-ribeiro` | yes | 160 × 110 m | 15 | 13 | yes | yes | no |
| `prototype-ribeiro-exposed` | yes | 160 × 110 m | 15 | 13 | yes | yes | no |
| `o-vau` | no | 240 × 180 m | 35 | 66 | no | no | no |

### O Vau (G1.5a)

- Expected: G1.5a O Vau, 240 × 180 m, 66 Romans and 35 Lusitanians.
- Available: **no**. G1.5a O Vau is not implemented in any accessible branch or checkout. The only accessible scenarios are the legacy patrol and the M1.2 prototype, both 160 × 110 m. This benchmark makes no compatibility claim for G1.5a.
- The legacy patrol is 160 × 110 m with 14 Lusitanians and 8 Romans; it is not O Vau. The M1.2 prototype is also 160 × 110 m and is not O Vau.

## 2. Methodology

- Seeds: 1–500 (500 per strategy per scenario).
- Strategies: no-attack, full-ambush, concentrated-attack, early-retreat, delayed-retreat, selective-engagement.
- Scenarios: legacy-patrol, prototype-ribeiro, prototype-ribeiro-exposed.
- Every strategy acts only through the simulator's `command()` path and only inspects `visibleEnemies()`; hidden enemy positions are not available to it.
- A run that throws or never reaches an outcome is recorded as `failed` or `incomplete` and is excluded from outcome and casualty statistics.
- Casualty accounting is checked per side: `start = alive + dead + fled + withdrawn + escaped`.
- A group is "stuck" when it has an active order (`atacar`, `mover`, `retirar`), is not engaged, and makes no progress for 20 s.
- Repeat, stress and same-version comparison are reported in section 9.

Command used for this report:

```
node tools/tactical-benchmark/index.mjs --seeds 500 --scenario all --repeat 2 --stress --stress-seeds 1000 --stress-scenario legacy-patrol --compare C:/Users/joseb/OneDrive/Desktop/viriato-fps --out production/qa/evidence/tactical-benchmark --json --csv --report docs/tactical/tactical-benchmark-baseline.md
```

## 3. Results

### Legacy patrol — A curva do ribeiro (scenarios.ambush)

- Kind: `legacy-patrol`
- Field: 160 × 110 m
- Sides: 14 Lusitanians / 8 Romans
- Groups: 3 Lusitanian / 2 Roman
- Capabilities: detection no, Roman AI no, cover no, cargo no

- Two groups of 5 warriors and 4 slingers ambush a patrol of 6 legionaries and 2 velites.
- The patrol marches east along y = 55 and leaves the field if it is not stopped.
- The simulator exposes no Roman detection or reaction in this scenario; those metrics are reported as unavailable, not as zero.

#### Outcome distribution

| Strategy | Runs | Victories | Defeats | Retreats | Escaped | Timeout | Failed | Incomplete | Abnormal |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 500 | 0 | 0 | 0 | 500 | 0 | 0 | 0 | 0 |
| full-ambush | 500 | 500 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| concentrated-attack | 500 | 500 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| early-retreat | 500 | 0 | 0 | 500 | 0 | 0 | 0 | 0 | 0 |
| delayed-retreat | 500 | 0 | 0 | 500 | 0 | 0 | 0 | 0 | 0 |
| selective-engagement | 500 | 0 | 0 | 500 | 0 | 0 | 0 | 0 | 0 |

#### Casualties, ratios and duration

| Strategy | Friendly dead mean | median | p90 | Enemy dead mean | median | p90 | Friendly ratio | Enemy ratio | Duration mean | median |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0% | 0.0% | 105.8 | 105.8 |
| full-ambush | 1.0 | 1.0 | 1.0 | 7.0 | 7.0 | 7.0 | 7.1% | 87.5% | 67.8 | 68.1 |
| concentrated-attack | 1.0 | 1.0 | 1.0 | 7.0 | 7.0 | 7.0 | 7.1% | 87.5% | 80.9 | 81.2 |
| early-retreat | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0% | 0.0% | 14.2 | 14.2 |
| delayed-retreat | 0.0 | 0.0 | 0.0 | 2.1 | 2.0 | 2.0 | 0.0% | 26.0% | 63.9 | 63.9 |
| selective-engagement | 0.0 | 0.0 | 0.0 | 2.5 | 2.0 | 3.0 | 0.0% | 31.1% | 83.6 | 92.9 |

#### Distributions (percentiles)

| Strategy | Friendly p10 / p50 / p90 | Enemy p10 / p50 / p90 | Duration p10 / p50 / p90 |
| --- | --- | --- | --- |
| no-attack | 0.0 / 0.0 / 0.0 | 0.0 / 0.0 / 0.0 | 105.8 / 105.8 / 105.8 |
| full-ambush | 1.0 / 1.0 / 1.0 | 7.0 / 7.0 / 7.0 | 67.2 / 68.1 / 68.1 |
| concentrated-attack | 1.0 / 1.0 / 1.0 | 7.0 / 7.0 / 7.0 | 79.0 / 81.2 / 81.9 |
| early-retreat | 0.0 / 0.0 / 0.0 | 0.0 / 0.0 / 0.0 | 14.2 / 14.2 / 14.2 |
| delayed-retreat | 0.0 / 0.0 / 0.0 | 2.0 / 2.0 / 2.0 | 63.9 / 63.9 / 63.9 |
| selective-engagement | 0.0 / 0.0 / 0.0 | 2.0 / 2.0 / 3.0 | 65.0 / 92.9 / 92.9 |

#### Withdrawals, stuck groups and timing

| Strategy | Withdrawal rate | Orderly share | Stuck groups | Battles with stuck | First engagement (median) | First detection (median) | Detection available | Roman reactions |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 0.0% | — | 0 | 0 | — | unavailable | no | unavailable |
| full-ambush | 0.0% | — | 0 | 0 | 43.1 | unavailable | no | unavailable |
| concentrated-attack | 0.0% | — | 0 | 0 | 43.1 | unavailable | no | unavailable |
| early-retreat | 100.0% | 100.0% | 0 | 0 | — | unavailable | no | unavailable |
| delayed-retreat | 100.0% | 100.0% | 0 | 0 | 43.1 | unavailable | no | unavailable |
| selective-engagement | 100.0% | 100.0% | 0 | 0 | 45.0 | unavailable | no | unavailable |

#### Strategy command audit

| Strategy | Orders | Refused | Refusal rate | Signal at (median) | Attack orders | Attack targets | Retreat orders |
| --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 0 | 0 | — | — | 0 | — | 0 |
| full-ambush | 2500 | 0 | 0.0% | 40.0 | 2000 | legionarios, velites | 0 |
| concentrated-attack | 2000 | 0 | 0.0% | 40.0 | 1500 | legionarios | 0 |
| early-retreat | 2000 | 0 | 0.0% | 0.0 | 0 | — | 1500 |
| delayed-retreat | 3500 | 0 | 0.0% | 40.0 | 1500 | legionarios, velites | 1500 |
| selective-engagement | 3000 | 0 | 0.0% | 40.0 | 1000 | velites | 1500 |

#### Best and worst seeds

| Strategy | Best seeds (seed: enemy dead − friendly dead) | Worst seeds |
| --- | --- | --- |
| no-attack | 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 | 500: 0, 499: 0, 498: 0, 497: 0, 496: 0 |
| full-ambush | 1: 6, 2: 6, 3: 6, 4: 6, 5: 6 | 500: 6, 499: 6, 498: 6, 497: 6, 496: 6 |
| concentrated-attack | 1: 6, 2: 6, 3: 6, 4: 6, 5: 6 | 500: 6, 499: 6, 498: 6, 497: 6, 496: 6 |
| early-retreat | 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 | 500: 0, 499: 0, 498: 0, 497: 0, 496: 0 |
| delayed-retreat | 4: 3, 30: 3, 43: 3, 67: 3, 107: 3 | 500: 2, 499: 2, 498: 2, 497: 2, 496: 2 |
| selective-engagement | 5: 3, 8: 3, 9: 3, 10: 3, 11: 3 | 499: 2, 498: 2, 497: 2, 492: 2, 491: 2 |

### M1.2 prototype — A curva do ribeiro (hidden pincer)

- Kind: `prototype`
- Field: 160 × 110 m
- Sides: 15 Lusitanians / 13 Romans
- Groups: 4 Lusitanian / 3 Roman
- Capabilities: detection yes, Roman AI yes, cover yes, cargo no

- The playable M1.2 scenario: four band groups hidden in woods against a column of 5 + 3 + 5 Romans.
- Includes the provisional Roman stub (detection, support, pursuit, hold) from proto/roman-stub.js.
- The hidden pincer means the column may never spot the band; a null first-detection time is a legitimate "not detected", not missing data.

#### Outcome distribution

| Strategy | Runs | Victories | Defeats | Retreats | Escaped | Timeout | Failed | Incomplete | Abnormal |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 500 | 0 | 0 | 0 | 500 | 0 | 0 | 0 | 0 |
| full-ambush | 500 | 479 | 21 | 0 | 0 | 0 | 0 | 0 | 0 |
| concentrated-attack | 500 | 177 | 323 | 0 | 0 | 0 | 0 | 0 | 0 |
| early-retreat | 500 | 0 | 0 | 500 | 0 | 0 | 0 | 0 | 0 |
| delayed-retreat | 500 | 0 | 0 | 500 | 0 | 0 | 0 | 0 | 0 |
| selective-engagement | 500 | 174 | 154 | 172 | 0 | 0 | 0 | 0 | 0 |

#### Casualties, ratios and duration

| Strategy | Friendly dead mean | median | p90 | Enemy dead mean | median | p90 | Friendly ratio | Enemy ratio | Duration mean | median |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0% | 0.0% | 120.9 | 120.9 |
| full-ambush | 7.1 | 7.0 | 9.0 | 11.0 | 11.0 | 11.0 | 47.0% | 84.4% | 138.4 | 139.7 |
| concentrated-attack | 9.8 | 12.0 | 12.0 | 7.6 | 8.0 | 10.0 | 65.1% | 58.3% | 144.3 | 142.6 |
| early-retreat | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0% | 0.0% | 15.6 | 15.6 |
| delayed-retreat | 0.5 | 1.0 | 1.0 | 0.7 | 1.0 | 1.0 | 3.4% | 5.0% | 68.1 | 68.5 |
| selective-engagement | 4.0 | 4.0 | 9.0 | 5.8 | 5.0 | 8.0 | 26.5% | 44.8% | 113.0 | 96.3 |

#### Distributions (percentiles)

| Strategy | Friendly p10 / p50 / p90 | Enemy p10 / p50 / p90 | Duration p10 / p50 / p90 |
| --- | --- | --- | --- |
| no-attack | 0.0 / 0.0 / 0.0 | 0.0 / 0.0 / 0.0 | 120.2 / 120.9 / 121.6 |
| full-ambush | 6.0 / 7.0 / 9.0 | 11.0 / 11.0 / 11.0 | 111.8 / 139.7 / 163.5 |
| concentrated-attack | 5.0 / 12.0 / 12.0 | 5.0 / 8.0 / 10.0 | 136.7 / 142.6 / 155.8 |
| early-retreat | 0.0 / 0.0 / 0.0 | 0.0 / 0.0 / 0.0 | 15.6 / 15.6 / 15.6 |
| delayed-retreat | 0.0 / 1.0 / 1.0 | 0.0 / 1.0 / 1.0 | 64.1 / 68.5 / 71.3 |
| selective-engagement | 0.0 / 4.0 / 9.0 | 3.0 / 5.0 / 8.0 | 70.0 / 96.3 / 200.4 |

#### Withdrawals, stuck groups and timing

| Strategy | Withdrawal rate | Orderly share | Stuck groups | Battles with stuck | First engagement (median) | First detection (median) | Detection available | Roman reactions |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 0.0% | — | 0 | 0 | — | — | yes | 0 |
| full-ambush | 0.0% | 0.0% | 0 | 0 | 44.5 | — | yes | 438 |
| concentrated-attack | 0.0% | 0.0% | 111 | 111 | 44.5 | — | yes | 1055 |
| early-retreat | 100.0% | 100.0% | 0 | 0 | — | — | yes | 0 |
| delayed-retreat | 100.0% | 100.0% | 0 | 0 | 44.5 | — | yes | 432 |
| selective-engagement | 65.2% | 90.5% | 157 | 157 | 45.3 | — | yes | 698 |

#### Strategy command audit

| Strategy | Orders | Refused | Refusal rate | Signal at (median) | Attack orders | Attack targets | Retreat orders |
| --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 0 | 0 | — | — | 0 | — | 0 |
| full-ambush | 4167 | 0 | 0.0% | 40.7 | 3667 | retaguarda, vanguarda, velites | 0 |
| concentrated-attack | 5317 | 0 | 0.0% | 40.7 | 4817 | retaguarda, vanguarda, velites | 0 |
| early-retreat | 2500 | 0 | 0.0% | 0.0 | 0 | — | 2000 |
| delayed-retreat | 4500 | 0 | 0.0% | 40.7 | 2000 | vanguarda, velites | 2000 |
| selective-engagement | 3157 | 6 | 0.2% | 40.7 | 1500 | velites | 1151 |

#### Best and worst seeds

| Strategy | Best seeds (seed: enemy dead − friendly dead) | Worst seeds |
| --- | --- | --- |
| no-attack | 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 | 500: 0, 499: 0, 498: 0, 497: 0, 496: 0 |
| full-ambush | 73: 9, 91: 9, 178: 8, 77: 7, 262: 7 | 405: -5, 500: -4, 411: -4, 387: -4, 360: -4 |
| concentrated-attack | 71: 8, 430: 8, 69: 7, 134: 7, 228: 7 | 456: -8, 376: -8, 324: -8, 264: -8, 259: -8 |
| early-retreat | 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 | 500: 0, 499: 0, 498: 0, 497: 0, 496: 0 |
| delayed-retreat | 73: 2, 91: 2, 178: 2, 3: 1, 4: 1 | 500: -1, 498: -1, 495: -1, 494: -1, 493: -1 |
| selective-engagement | 49: 6, 76: 6, 174: 6, 195: 6, 211: 6 | 486: -2, 478: -2, 468: -2, 462: -2, 453: -2 |

### M1.2 prototype — exposed band (detection probe)

- Kind: `prototype`
- Field: 160 × 110 m
- Sides: 15 Lusitanians / 13 Romans
- Groups: 4 Lusitanian / 3 Roman
- Capabilities: detection yes, Roman AI yes, cover yes, cargo no

- Same battle as prototype-ribeiro but the band starts on an exposed line near the road.
- Used only to exercise the Roman detection and reaction metrics that the simulator exposes.

#### Outcome distribution

| Strategy | Runs | Victories | Defeats | Retreats | Escaped | Timeout | Failed | Incomplete | Abnormal |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 500 | 0 | 0 | 0 | 500 | 0 | 0 | 0 | 0 |
| full-ambush | 500 | 125 | 350 | 0 | 25 | 0 | 0 | 0 | 0 |
| concentrated-attack | 500 | 37 | 401 | 0 | 62 | 0 | 0 | 0 | 0 |
| early-retreat | 500 | 0 | 0 | 500 | 0 | 0 | 0 | 0 | 0 |
| delayed-retreat | 500 | 0 | 500 | 0 | 0 | 0 | 0 | 0 | 0 |
| selective-engagement | 500 | 104 | 170 | 0 | 226 | 0 | 0 | 0 | 0 |

#### Casualties, ratios and duration

| Strategy | Friendly dead mean | median | p90 | Enemy dead mean | median | p90 | Friendly ratio | Enemy ratio | Duration mean | median |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 9.2 | 9.0 | 10.0 | 0.3 | 0.0 | 1.0 | 61.4% | 2.4% | 161.9 | 161.6 |
| full-ambush | 11.3 | 12.0 | 13.0 | 6.2 | 6.0 | 7.0 | 75.4% | 47.6% | 172.8 | 173.3 |
| concentrated-attack | 11.6 | 12.0 | 13.0 | 4.9 | 5.0 | 6.0 | 77.6% | 37.9% | 180.8 | 176.1 |
| early-retreat | 0.2 | 0.0 | 1.0 | 0.0 | 0.0 | 0.0 | 1.1% | 0.0% | 15.9 | 15.9 |
| delayed-retreat | 6.3 | 6.0 | 7.0 | 0.4 | 0.0 | 1.0 | 42.1% | 2.7% | 101.2 | 101.7 |
| selective-engagement | 9.2 | 9.0 | 10.0 | 4.0 | 4.0 | 5.0 | 61.1% | 30.8% | 158.0 | 174.3 |

#### Distributions (percentiles)

| Strategy | Friendly p10 / p50 / p90 | Enemy p10 / p50 / p90 | Duration p10 / p50 / p90 |
| --- | --- | --- | --- |
| no-attack | 9.0 / 9.0 / 10.0 | 0.0 / 0.0 / 1.0 | 148.1 / 161.6 / 173.1 |
| full-ambush | 9.0 / 12.0 / 13.0 | 5.0 / 6.0 / 7.0 | 159.4 / 173.3 / 186.2 |
| concentrated-attack | 9.0 / 12.0 / 13.0 | 4.0 / 5.0 / 6.0 | 160.7 / 176.1 / 220.2 |
| early-retreat | 0.0 / 0.0 / 1.0 | 0.0 / 0.0 / 0.0 | 15.9 / 15.9 / 15.9 |
| delayed-retreat | 6.0 / 6.0 / 7.0 | 0.0 / 0.0 / 1.0 | 93.7 / 101.7 / 107.6 |
| selective-engagement | 9.0 / 9.0 / 10.0 | 3.0 / 4.0 / 5.0 | 111.6 / 174.3 / 187.5 |

#### Withdrawals, stuck groups and timing

| Strategy | Withdrawal rate | Orderly share | Stuck groups | Battles with stuck | First engagement (median) | First detection (median) | Detection available | Roman reactions |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 0.0% | 0.0% | 60 | 60 | 16.4 | 4.0 | yes | 1731 |
| full-ambush | 0.0% | 0.0% | 19 | 19 | 16.4 | 4.0 | yes | 2686 |
| concentrated-attack | 0.0% | 0.0% | 160 | 160 | 16.4 | 4.0 | yes | 2728 |
| early-retreat | 100.0% | 100.0% | 0 | 0 | — | — | yes | 76 |
| delayed-retreat | 100.0% | 79.4% | 19 | 19 | 16.4 | 4.0 | yes | 2322 |
| selective-engagement | 34.0% | 43.1% | 236 | 236 | 16.4 | 4.0 | yes | 2838 |

#### Strategy command audit

| Strategy | Orders | Refused | Refusal rate | Signal at (median) | Attack orders | Attack targets | Retreat orders |
| --- | --- | --- | --- | --- | --- | --- | --- |
| no-attack | 0 | 0 | — | — | 0 | — | 0 |
| full-ambush | 2504 | 0 | 0.0% | 77.0 | 2004 | retaguarda, vanguarda, velites | 0 |
| concentrated-attack | 3832 | 0 | 0.0% | 77.0 | 3332 | retaguarda, vanguarda, velites | 0 |
| early-retreat | 2500 | 0 | 0.0% | 0.0 | 0 | — | 2000 |
| delayed-retreat | 2500 | 0 | 0.0% | 77.0 | 1000 | retaguarda, vanguarda, velites | 1000 |
| selective-engagement | 1269 | 13 | 1.0% | 77.0 | 500 | velites | 256 |

#### Best and worst seeds

| Strategy | Best seeds (seed: enemy dead − friendly dead) | Worst seeds |
| --- | --- | --- |
| no-attack | 4: -8, 6: -8, 8: -8, 10: -8, 15: -8 | 497: -10, 486: -10, 483: -10, 481: -10, 479: -10 |
| full-ambush | 29: -1, 176: -1, 379: -1, 2: -2, 4: -2 | 325: -12, 281: -12, 195: -12, 152: -12, 114: -12 |
| concentrated-attack | 22: -2, 101: -2, 120: -2, 157: -2, 243: -2 | 490: -10, 401: -10, 367: -10, 335: -10, 326: -10 |
| early-retreat | 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 | 496: -1, 491: -1, 490: -1, 482: -1, 479: -1 |
| delayed-retreat | 8: -5, 10: -5, 11: -5, 15: -5, 16: -5 | 479: -8, 477: -8, 446: -8, 334: -8, 276: -8 |
| selective-engagement | 119: -2, 162: -2, 186: -2, 222: -2, 242: -2 | 481: -7, 479: -7, 477: -7, 446: -7, 436: -7 |

## 4. Automated strategy audit

All strategies use the same command restrictions as a human player. They never read hidden enemy groups, never push signals directly, and never mutate the battle state. The table above records the orders actually issued and refused.

### no-attack — No attack

- Intent: Never signal and never attack; measure what the unopposed column does.
- Commands: none
- Weaknesses:
  - Not a plausible player plan; it is a control for the cost of doing nothing.
  - In the hidden scenarios the band stays concealed, so the column simply leaves.

### full-ambush — Full ambush

- Intent: Signal in the kill zone, send warriors at the legionaries and slingers at the velites, retarget every 2 s.
- Commands: signal + attack + retarget
- Weaknesses:
  - Fixed trigger at the scenario kill zone; a human can read the column order and choose a better moment.
  - No withdrawal threshold: it fights until the battle ends.
  - Retargets only unengaged groups; it does not pull a group out of a losing melee.

### concentrated-attack — Concentrated attack

- Intent: Signal in the kill zone and put every group on the largest visible Roman group.
- Commands: signal + attack + retarget
- Weaknesses:
  - Ignores the ranged screen and exposes the band to velite darts.
  - No flanking or reserve; all groups commit to the same target.

### early-retreat — Early retreat

- Intent: Signal immediately and leave before contact.
- Commands: signal + retreat
- Weaknesses:
  - Wastes the surprise of the signal.
  - Does not test the Roman reaction; it is a baseline for a bloodless withdrawal.

### delayed-retreat — Delayed retreat

- Intent: Signal and attack in the kill zone, then withdraw after 8 s of contact.
- Commands: signal + attack + retreat
- Weaknesses:
  - The 8 s delay is fixed, not adapted to casualties or morale.
  - A group already routing cannot be saved by the retreat order.

### selective-engagement — Selective engagement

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
- Timeouts (`tempo`): 0
- Runs with at least one stuck group: 762

**Stuck groups** — 762 runs, aggregated by group and order

- `romanos/velites (retirar)`: 724 occurrences, longest 52.5 s without progress
- `romanos/velites (mover)`: 38 occurrences, longest 41.6 s without progress

Examples:
- `prototype-ribeiro` seed 2 / concentrated-attack: velites (retirar, 20.4 s)
- `prototype-ribeiro` seed 3 / concentrated-attack: velites (retirar, 41.3 s)
- `prototype-ribeiro` seed 7 / concentrated-attack: velites (retirar, 41.8 s)
- `prototype-ribeiro` seed 19 / concentrated-attack: velites (retirar, 40.8 s)
- `prototype-ribeiro` seed 25 / concentrated-attack: velites (retirar, 41.3 s)
- … and 757 more runs


## 6. Suspected balance signals (diagnostic only)

### Legacy patrol — A curva do ribeiro (scenarios.ambush)

- `no-attack`: 0.0% victories, 0.0 friendly dead on average. This is the cost of doing nothing in this scenario.
- `full-ambush`: 100.0% victories, 1.0 friendly and 7.0 enemy dead on average.
- `concentrated-attack`: 100.0% victories, 1.0 friendly and 7.0 enemy dead on average.
- `selective-engagement`: 0.0% victories, 0.0 friendly and 2.5 enemy dead on average; it is a screen-clearing plan, not a battle-winning one.
- `early-retreat`: 100.0% retreats, 0.0 friendly dead on average.

These are diagnostic signals from six scripted plans on a fixed seed range. They are not a balance verdict and no combat value was changed.

### M1.2 prototype — A curva do ribeiro (hidden pincer)

- `no-attack`: 0.0% victories, 0.0 friendly dead on average. This is the cost of doing nothing in this scenario.
- `full-ambush`: 95.8% victories, 7.1 friendly and 11.0 enemy dead on average.
- `concentrated-attack`: 35.4% victories, 9.8 friendly and 7.6 enemy dead on average.
- `selective-engagement`: 34.8% victories, 4.0 friendly and 5.8 enemy dead on average; it is a screen-clearing plan, not a battle-winning one.
- `early-retreat`: 100.0% retreats, 0.0 friendly dead on average.

These are diagnostic signals from six scripted plans on a fixed seed range. They are not a balance verdict and no combat value was changed.

### M1.2 prototype — exposed band (detection probe)

- `no-attack`: 0.0% victories, 9.2 friendly dead on average. This is the cost of doing nothing in this scenario.
- `full-ambush`: 25.0% victories, 11.3 friendly and 6.2 enemy dead on average.
- `concentrated-attack`: 7.4% victories, 11.6 friendly and 4.9 enemy dead on average.
- `selective-engagement`: 20.8% victories, 9.2 friendly and 4.0 enemy dead on average; it is a screen-clearing plan, not a battle-winning one.
- `early-retreat`: 100.0% retreats, 0.2 friendly dead on average.

These are diagnostic signals from six scripted plans on a fixed seed range. They are not a balance verdict and no combat value was changed.


## 7. Limitations

### Baseline scope

- The accessible baseline is the legacy patrol (`src/tactical/scenarios.js`, 160 × 110 m, 14 Lusitanians vs 8 Romans) and the M1.2 prototype (`src/tactical/proto/session.js`, 160 × 110 m, 15 vs 13).
- **G1.5a O Vau (240 × 180 m, 35 Lusitanians vs 66 Romans) is not implemented in any accessible checkout.** No result in this report is a G1.5a result and no compatibility is claimed.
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

- Result fingerprint (SHA-256): `bb3b14d580fee5658cde05d267a0f8197d25327f07619f87ceb1c4ff0bacad0a`.
- Wall time: 33778 ms for 9000 runs (266.4 runs/s).
- RSS before / after / peak: 53.2 / 150.0 / 150.3 MiB.
- Repeat: 2 identical passes; fingerprints match (bb3b14d580fe, bb3b14d580fe).
- Stress: 1000 seeds × 6 strategies on `legacy-patrol`; 6951 ms, 863.2 runs/s, peak RSS 178.3 MiB, fingerprint `1774bbadb459`.
- Same-version comparison: 9000 runs compared; zero differences.
- Benchmark tests: `node --test tests/tactical-benchmark.test.mjs`.
- Full regression: `node --test tests/*.test.mjs` (the `map-assets` test needs the optional `meshoptimizer` package, which is absent in this environment).
- Smoke: `node tools/smoke.mjs`.

