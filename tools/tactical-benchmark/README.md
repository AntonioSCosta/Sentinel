# Tactical benchmark laboratory

Headless, deterministic benchmark for tactical battles. Reuses `src/tactical/sim.js` and `src/tactical/scenarios.js`.

## Usage

```
node tools/tactical-benchmark/index.mjs [--seeds 20|100|500|1000] [--strategy name|all] [--compare <root>] [--out <dir>] [--json] [--csv]
```

Strategies: no-attack, full-ambush, concentrated-attack, early-retreat, delayed-retreat, selective-engagement.

## Metrics

- outcome, duration (t), ticks
- friendly/enemy casualties
- retreats
- Roman detection (revealed groups)
- stuck groups, abnormal outcomes
- per-strategy summary

## Extending to convoy objectives

The benchmark uses `scenarios.ambush(seed)` by default. To support convoy objectives (assalto-coluna), add a scenario factory in `src/tactical/scenarios.js` (or pass a custom factory to `runOne`) that builds a battle with convoy groups and exits. The adapter exposes `createBattle`, `command`, `scenarios`; metrics collection is strategy-agnostic. Add a new strategy in `strategies.mjs` that issues `atacar` orders against convoy targets.

## Isolation

All code is in `tools/tactical-benchmark/`. No production code is modified. Tests: `tests/tactical-benchmark.test.mjs`.