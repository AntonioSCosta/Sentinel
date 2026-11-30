# Tactical benchmark laboratory

Headless, deterministic, diagnostic-only benchmark for the tactical battle
simulator. It imports the production simulator through `adapter.mjs`; it never
modifies gameplay, combat balance, pathfinding, AI, terrain or visual code.

## Usage

```sh
node tools/tactical-benchmark/index.mjs [options]
```

| Option | Default | Meaning |
| --- | --- | --- |
| `--seeds <n>` | `20` | seeds `1..n` per strategy per scenario |
| `--strategy <name\|all>` | `all` | one strategy or a comma-separated list |
| `--scenario <id\|all>` | `legacy-patrol` | scenario, comma-separated list, or `all` |
| `--compare <root>` | — | run the same suite on another checkout and diff it |
| `--repeat <n>` | `1` | repeat the suite `n` times and compare fingerprints |
| `--stress` | off | extra `--stress-seeds` pass on `--stress-scenario` |
| `--stress-seeds <n>` | `1000` | stress seed count |
| `--stress-scenario <id>` | `legacy-patrol` | stress scenario |
| `--out <dir>` | `production/qa/evidence/tactical-benchmark` | evidence directory |
| `--json` | off | write `benchmark.json` |
| `--csv` | off | write `benchmark.csv` |
| `--report <file>` | — | write the Markdown baseline report |
| `--quiet` | off | less console output |

Example (500 seeds, six strategies, JSON + CSV + report, repeat and stress):

```sh
node tools/tactical-benchmark/index.mjs \
  --seeds 500 --scenario legacy-patrol \
  --repeat 2 --stress --stress-seeds 1000 \
  --json --csv --report docs/tactical/tactical-benchmark-baseline.md
```

## Scenarios

| id | source | field | sides | Roman AI | detection | cargo |
| --- | --- | --- | --- | --- | --- | --- |
| `legacy-patrol` | `src/tactical/scenarios.js` (`ambush`) | 160 × 110 m | 14 Lusitanians / 8 Romans | no | no | no |
| `prototype-ribeiro` | `src/tactical/proto/session.js` (hidden pincer) | 160 × 110 m | 15 / 13 | provisional stub | yes | no |
| `prototype-ribeiro-exposed` | same, band on an exposed line | 160 × 110 m | 15 / 13 | provisional stub | yes | no |
| `o-vau` | G1.5a — **not available** | 240 × 180 m (expected) | 35 / 66 (expected) | — | — | — |

`legacy-patrol` is the primary baseline: two groups of 5 warriors plus 4
slingers (14 men) ambush a patrol of 6 legionaries and 2 velites (8 men) on a
straight road. The simulator exposes no Roman detection or reaction there, so
those metrics are reported as **unavailable**, never as zero.

`prototype-ribeiro` is the playable M1.2 scenario with the provisional Roman
stub (`proto/roman-stub.js`). The exposed variant only exists to exercise the
detection/reaction metrics.

The simulator on `main` includes O Vau patrol and G1.5b convoy gameplay. This
laboratory release has no O Vau driver yet. The `o-vau` entry returns an
unavailable result. The baseline report and older availability messages
describe the original benchmark checkout.

## Strategies

Each strategy is a scripted player plan. It may only:

- inspect `driver.visibleEnemies()` for enemy information;
- inspect `driver.ownGroups()` for its own groups;
- act through `driver.command()`, so the simulator applies the same legality
  checks as for a human player.

It may not read hidden enemy groups, push signals directly, or mutate the
battle. The test suite checks this against the strategy source and against a
battle with a deliberately hidden Roman group.

| strategy | intent | main weakness |
| --- | --- | --- |
| `no-attack` | never signal or attack | control for the cost of doing nothing |
| `full-ambush` | signal in the kill zone; warriors on legionaries, slingers on velites | fixed trigger, no withdrawal threshold |
| `concentrated-attack` | put every group on the largest visible Roman group | ignores the velite screen |
| `early-retreat` | signal at once and leave | wastes the surprise |
| `delayed-retreat` | attack in the kill zone, withdraw after 8 s | fixed delay, not adapted to casualties |
| `selective-engagement` | warriors clear the velites, slingers hold, then withdraw | never attacks legionaries |

## Metrics

Per run: outcome, duration, ticks, friendly/enemy casualties and ratios,
withdrawals/fled/escaped, first engagement, first blood/charge/volley, Roman
detection and reactions (when available), stuck groups, timeouts, abnormal
outcomes, accounting check, order counts and refusals, best/worst seeds.

Per strategy: outcome distribution and rates, mean/median/percentiles
(p10/p25/p50/p75/p90/p95/p99) for casualties, ratios and duration, withdrawal
rate and orderly share, detection availability, stuck groups, refusals.

Accounting is checked per side:

```
start = alive + dead + fled + withdrawn + escaped
```

Runs that throw or never reach an outcome are recorded as `failed` or
`incomplete` and **excluded** from outcome and casualty statistics.

A group is "stuck" when it has an active order (`atacar`, `mover`, `retirar`),
is not engaged, and makes no progress for 20 s.

## Reproducibility

Every run records the checkout path, branch/HEAD, the last commit that touched
`src/tactical/sim.js`, and SHA-256 hashes of `sim.js`, `data.js`, `combat.js`,
`scenarios.js` and `proto/session.js`. The suite produces a fingerprint over
the fields that must not change between identical runs. `--repeat` compares
fingerprints across passes; `--compare <root>` diffs two checkouts field by
field and reports zero differences when they match.

## Extending to G1.5b convoy objectives

`g15b.mjs` validates a provisional metrics interface. The released O Vau
convoy already exposes a frozen `convoyResult()` through its session. The
laboratory has yet to connect to it, so `readConvoyMetrics()` returns
`available: false`. See `docs/tactical/g15b-vau-convoy.md` for the current
session contract.

`convoyMetricsFromContract(contract)` maps the legacy M3 battle → campaign
contract:

- `cargo[].disposition`: `captured` → `cargoExtracted`, `escaped` →
  `cargoDelivered`, `destroyed` → `cargoDestroyed`, `unclaimed` →
  `cargoUnclaimed`;
- `groups[].withdrawn` → `orderlyWithdrawals` (`{ groups, men }`);
- `ticksElapsed × DT` → `convoyDelaySeconds` when no explicit delay is given;
- `objectiveEvidence[0]` → `objective` (`code`, optional `targetRef`,
  `achieved`);
- `outcome` → provisional `tacticalSuccessGrade`
  (`decisive`, `clear`, `marginal`, `failure`, `unknown`).

The future O Vau adapter reads cargo dispositions and troop exits from the
frozen result and should leave convoy delay unavailable until there is an
explicit measure. G1.5b `finishTick` describes elapsed raid time.

## Isolation

All code lives in `tools/tactical-benchmark/`; tests live in
`tests/tactical-benchmark.test.mjs`. No production module is modified.

```sh
node --test tests/tactical-benchmark.test.mjs
```
