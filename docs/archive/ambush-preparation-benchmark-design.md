# Ambush preparation benchmark ÔÇö design (future implementation)

Design-only document. No production code, simulator, trap mechanics or gameplay
is implemented here. The benchmark laboratory (`tools/tactical-benchmark/`) is the
host; this document defines the interfaces and metrics a future preparation
system must expose so it can be benchmarked.

## 1. Goal

Extend the tactical benchmark so that **ambush preparation** ÔÇö the player's
decisions before the Roman column arrives ÔÇö becomes a measurable, reproducible
variable, while keeping the benchmark headless, deterministic and diagnostic.

The benchmark must answer:
- Does preparation improve objective success?
- Does preparation create dominant or exploitable strategies?
- What is the cost/benefit of each preparation option?
- How does preparation interact with detection, terrain and Roman reactions?

## 2. Scope boundaries

- No production gameplay changes.
- No new trap mechanics in the simulator.
- Reuse the released G1.5b simulation and the canonical benchmark lab.
- Preparation is modelled as an **abstract, configurable layer** on top of the
  existing battle, not as new simulation rules.
- All new interfaces are optional and return `available: false` until implemented.

## 3. Preparation model (abstract)

A preparation is a declarative object applied to a battle before `tick()`:

```js
{
  mapId: string,                 // battlefield map
  placement: GroupPlacement[],    // initial troop positions
  budget: number,                // preparation resource units
  items: PreparationItem[],      // abstract obstacles/modifiers placed
}
```

### 3.1 Multiple battlefield maps
- Maps are identified by `mapId` and loaded through the adapter (like scenarios).
- Each map declares: dimensions, terrain, exits, concealment profile, nav grid.
- Benchmark runs are parameterised by `mapId`; results are reported per map.
- New maps must not change existing map fingerprints.

### 3.2 Initial troop placements
- `GroupPlacement = { id, role, men, x, y, facing, hidden }`.
- Placements are validated against map `canPlace` rules.
- Benchmark includes a `default` placement and a `random` placement generator
  (seeded) for replayability.
- Metrics compare `default` vs `random` vs `optimised` placements.

### 3.3 Preparation resource budgets
- `budget` is an integer number of preparation points.
- Each `PreparationItem` has a `cost` in points.
- The benchmark runs with fixed budgets (e.g. 0, 5, 10, 20) to measure
  diminishing returns.
- `budgetUsed` and `budgetRemaining` are reported per run.

### 3.4 Abstract obstacles and temporary movement modifiers
- `PreparationItem = { type, x, y, radius, duration, effect }`.
- `type` is an opaque string (e.g. `obstacle`, `slow`, `noise`, `decoy`).
- `effect` is a descriptor, not an implementation: `{ kind, magnitude, side }`.
- The benchmark does not interpret effects; it records them and lets the
  simulator apply them. Until the simulator supports them, items are recorded
  as `placed` but `effective: false`.
- Temporary modifiers expire after `duration` seconds.

### 3.5 Roman reactions to prepared objects
- Romans may detect, avoid, destroy or trigger prepared objects.
- Detection is modelled through the existing vision system (`battle.vision`).
- Reaction events: `objeto-detectado`, `objeto-destruido`, `objeto-activado`.
- Metrics: `objectsDetected`, `objectsTriggered`, `objectsDestroyed`, `romanReactionTime`.

## 4. Objectives

### 4.1 Patrol objectives
- Roman column marches from entry to exit (existing `escapou`/`vitoria`).
- Success: column does not escape (`vitoria`) or escapes with losses.

### 4.2 Convoy objectives (G1.5b)

The baseline is the released [O Vau convoy](./g15b-vau-convoy.md), with 66
Romans, 35 Lusitanians, three carts and six bundles. The benchmark adapter
uses `createVauSession({ seed, placement, convoy: true })` and issues orders
through `session.order()`. Strategies see their own groups and the
visibility-filtered convoy frame. Capture final outcomes from the frozen
`session.convoyResult()`, which is null until the raid finishes. Record
`contractVersion`, `rulesetVersion`, seed, placement and simulator commit.
Keep the native result grade (`major`, `success`, `limited`, `withdrawal`, or
`failure`) and the tuning used. The current thresholds are playtest values.

### 4.3 Cargo capture and withdrawal

- Send `{ type: 'convoy', group, kind, target: { kind, id } }` through the
  session for `immobilise`, `pickup` or `destroy`. Target kinds are `cart` and
  `cargo`. A `drop` order names the carrier group and omits the target. Use
  `retirar` or `retirar-bando` to withdraw. Only an orderly, physical exit
  secures a carried bundle.
- Sum cargo row `quantity` by `state.kind`. Report `secured` as extracted and
  report `destroyed`, `delivered`, `romanHeld`, `romanRecovered` and
  `unclaimed` separately. The final ledger provides one row per bundle.
- For orderly withdrawals count Lusitanian rows with `exitId` and sum their
  `survivors`. Keep each side's casualty and survivor totals separate from
  the grade. A run without a frozen result remains incomplete.
- `finishTick` measures elapsed raid time. Leave convoy delay unavailable
  until the simulator provides a separate measure. Any benchmark tick limit
  is diagnostic. The playable raid has no global countdown.

## 5. Benchmark interface extensions

### 5.1 Scenario registry
Add to `scenarios.mjs`:

```js
'prepared-ambush': {
  id: 'prepared-ambush',
  label: 'Prepared ambush (abstract)',
  available: false, // until simulator supports preparation
  field: { w, h },
  sides: { lusitanos, romanos },
  capabilities: { ..., preparation: false },
  create: (adapter, seed, preparation) => ...,
}
```

### 5.2 Driver
- `createPreparedDriver(adapter, seed, preparation)` wraps a session with the
  preparation applied before the first tick.
- Strategies receive `driver.preparation` (read-only) and may adapt.

### 5.3 Strategy audit
- All six strategies (plus new preparation-aware variants) must obey the
  same command restrictions (`command()` + `visibleEnemies()`).
- New strategies: `prepared-ambush-full`, `prepared-ambush-minimal`,
  `prepared-ambush-decoy`.
- Each declares `preparationCost` and `intendedEffect`.

## 6. Metrics

### 6.1 Player agency
- `distinctActions`: number of distinct order types issued per run.
- `replanCount`: number of times a strategy changes its plan mid-battle.
- `decisionLatency`: time between detection and first order.
- `preparationDiversity`: number of distinct item types used.

### 6.2 Tactical diversity
- `outcomeVariance`: spread of outcomes across seeds.
- `strategyDominance`: max win-rate gap between best and worst strategy.
- `exploitability`: whether a single strategy wins >90% of seeds.

### 6.3 Objective success
- `victoryRate`, `casualtyRatio`, `withdrawalRate`, `cargoExtracted`.
- Native G1.5b `grade` and terminal cargo totals from the frozen result.

### 6.4 Preparation cost
- `budgetUsed`, `budgetRemaining`, `costPerVictory`, `costPerCasualtyAvoided`.

### 6.5 Replayability
- `seedSensitivity`: outcome change rate when seed changes by 1.
- `placementSensitivity`: outcome change rate when placement changes.

## 7. Detection of dominant/exploitable strategies

- Run each strategy ├ù map ├ù budget ├ù placement combination.
- Flag a strategy as dominant if it wins >80% of seeds on ÔëÑ2 maps.
- Flag as exploitable if a counter-strategy exists that beats it >70%.
- Report `dominanceMatrix`: strategy ├ù strategy win rate.
- Compare lead-, centre- and rear-cart openings over matched seeds, placements
  and withdrawal plans. Report cargo and friendly losses alongside success.

## 8. Replayability across seeds

- Use the existing seed range (1..N).
- Add `--placement default|random|optimised` CLI option.
- Add `--budget N` CLI option.
- Add `--map id` CLI option.
- Results are keyed by `(map, placement, budget, strategy, seed)`.

## 9. Backward compatibility

- All new interfaces return `available: false` until the simulator supports them.
- Existing scenarios, strategies and metrics are unchanged.
- New metrics are additive (new columns, new tables).
- The baseline report template gains a "Preparation" section only when available.

## 10. Coordination

- Build on the canonical laboratory in [PR #52](https://github.com/AntonioSCosta/Sentinel/pull/52)
  and OpenCode's O Vau benchmark work. The preparation capability remains
  unavailable until the simulator exposes it.
- Preparation mechanics and planner implementation require separate approval.

## 11. Deliverable

A single Markdown document (`docs/tactical/ambush-preparation-benchmark-design.md`)
on branch `tools/ambush-preparation-benchmark-design`, ready for future
implementation. No code changes.
