# O Vau movement and simulation diagnostics

Diagnostic report for the G1.5a.1 O Vau benchmark. No production code was changed;
these findings are hypotheses and proposed corrections for Codex to evaluate.

## 0. Scope and method

- Checkpoint: `feature/guerrilla-g1` @ `268488eee35ec8229955e1db288a1abac4d2c45d`.
- Benchmark branch: `tools/tactical-benchmark-g1.5a` @ `314e184cfd9bd72d0057d5b1aac40e0e207c6047`.
- Baseline evidence: `production/qa/evidence/tactical-benchmark-o-vau/` (500 seeds ├ù 6 strategies, not committed).
- Diagnostic tool: `tools/tactical-benchmark/diagnose.mjs` (`--seed`, `--strategy`, `--scenario`, `--out`).
- Determinism and accounting were re-verified on this checkpoint (repeat identical, zero differences, 0 accounting failures).

## 1. Issue A ÔÇö Unopposed Roman column timeouts (no-attack)

### Symptom
`no-attack` on O Vau: 144 `escapou` and **356 `tempo`** out of 500 seeds (71.2 % timeouts).
Battle duration 516.2 s on average (max 600 s). 356 runs hit `maxTime`.

### Reproduction
- Seed 2, strategy `no-attack`: outcome `tempo`, t = 600.0, 2 stuck groups (`escolta2/mover`, `retaguarda/mover`).
- Seed 1: outcome `escapou`, t = 309.2, 0 stuck (all groups left).

### Evidence (diagnostic trace)
`diagnose.mjs --seed 2 --strategy no-attack` (see `diag-noattack-2.json`):
- 8 of 10 Roman groups reached the exit (`left = escapou`) at x Ôëê 281, y Ôëê 66.
- `escolta2` and `retaguarda` stopped at x Ôëê 282ÔÇô284, y Ôëê 63ÔÇô68, ~27ÔÇô30 m from the declared exit
  (`exits.romanos = [{x:-14,y:72}, {x:254,y:68.4}]`), with `order = mover`, `state = ativo`, `left = null`.
- Their `nav` state shows `still` growing and `pass` cycling; they never return `true` from `nav.move`.
- Total distance travelled by `retaguarda` Ôëê 420.6 m; it progressed smoothly until ~t = 200, then stalled.

### Root-cause hypothesis
The Roman march order is built once at battle creation:

```
roadAhead(x) = road.filter(p => p.x > x + 1) + roadAt(roadLen + 24)
```

`roadLen Ôëê 287.2`, so the final waypoint is `roadAt(311.2) Ôëê (282.9, 66.2)`, **beyond the exit at x = 254**.
A group only leaves the field when `nav.move` returns `true` at the last waypoint
(`dist(g, to) <= TUNING.arrive` = 2 m). The rear groups overshoot the exit, stop ~2.8 m short of
the final waypoint, and `nav.move` never returns `true` (terrain/separation prevents the final step).
Because `leave` is only evaluated at the last waypoint, the group stays on the field with a `mover`
order until `maxTime`.

### Classification
- **Permanent deadlock**, not temporary congestion: repathing cycles but never closes the gap.
- Not caused by terrain obstacles (navPassable = true), formation congestion (mates are far away),
  or the Roman controller (no controller action; pure march).

### Severity
High. It inflates `no-attack` duration to 600 s, dominates benchmark runtime, and makes the
"unopposed column" control uninformative.

### Proposed minimal corrections (for Codex, not applied here)
1. Make the exit trigger when a group crosses the exit coordinate, not only at the last path point
   (`sim.js` `act`, `mover` branch: check `dist(g, exitOf(battle, g)) <= TUNING.arrive` and `leave`).
2. Or clamp the march path's final point to the exit coordinate.
3. Or raise the `arrive` tolerance used by `nav.move` for the final waypoint.
Any of these must be validated against the G1.5a.1 hashes (`AFTER_G15`) and `tests/tactical-cargo.test.mjs`.

### Regression tests required
- A no-attack O Vau run must finish with outcome `escapou` (not `tempo`) for seeds 1ÔÇô20.
- No Roman group may remain on the field with an active `mover` order after `maxTime` in an unopposed march.
- Determinism: same seed, same outcome and duration.

## 2. Issue B ÔÇö Roman velite retreat stalls (274 occurrences)

### Symptom
`romanos/velites` with `retirar` orders (tactical withdrawal to a point) stall ~274 times across
the 500-seed run. The group reaches ~2.2 m of its destination and never arrives, so the order
never transitions to `manter`.

### Reproduction
- Seed 2, strategy `concentrated-attack`: velite stall at t = 128.0 (seconds = 29.9).
- Diagnostic: `diagnose.mjs --seed 2 --strategy concentrated-attack` (see `diag-velite-2.json`).

### Evidence
Trace shows the velite order changing `manter ÔåÆ retirar(73.7, 93.2) ÔåÆ manter ÔåÆ retirar(73.7, 93.2)`.
At t = 130ÔÇô135 the group moves from (54, 86) to (73.6, 91.0), then stops at (73.6, 91.0) with
destination (73.7, 93.2), distance Ôëê 2.2 m. `nav.move` never returns `true`.

### Root-cause hypothesis
Same arrive-threshold problem as Issue A, but triggered by a tactical withdrawal destination chosen
by `roman-vau.js` (the `back` point). The destination may lie in a spot where the group cannot
close the final 2 m (terrain/separation). The controller re-issues `retirar` to the same point,
so the group oscillates between moving and stalling but never completes.

### Severity
Medium. Affects Roman velite behaviour and, by extension, any group using tactical withdrawal
(including convoy escorts, see ┬º5).

### Proposed minimal corrections
1. In `sim.js`, `retirar` with x/y: transition to `manter` when `dist(g, {x,y}) <= TUNING.arrive * k`
   (e.g. k = 2) rather than requiring exact arrival.
2. Or have `roman-vau.js` pick withdrawal destinations on passable, low-squeeze ground
   (`nav.clearAt >= radius(men)`).
3. Or have `nav.move` report arrival at a larger tolerance for the final waypoint.

### Regression tests required
- A Roman velite group issued `retirar(x, y)` must transition to `manter` within 5 s of reaching
  the destination cell.
- No group may remain with an active `retirar(x, y)` order for more than 30 s without moving.

## 3. Benchmark correctness validation

### 3.1 Test count discrepancy (732/733 vs 837)
- The original repository (57 test files) reports 732/733 (the 1 failure is `map-assets.test.mjs`).
- The G1.5a.1 checkpoint (70 test files) reports 851 tests, 848 pass, 3 fail.
  - 837 = base checkpoint without the 14 benchmark tests added by this work.
  - 851 = 837 + 14 benchmark tests.
  - 848 = 851 ÔêÆ 3 (all three failures are `map-assets.test.mjs`).
- The "3 failures" are **three test cases inside a single file** (`map-assets.test.mjs`), all failing
  for the same reason: a Windows path bug (`C:\C:\Users\...`), not three independent regressions.

### 3.2 Windows path handling
`map-assets.test.mjs` builds
```
const BUDGETS = new URL('../assets/map/budgets.json', import.meta.url).pathname;
```
On Windows this yields `/C:/.../assets/map/budgets.json` (leading slash), which then becomes
`C:\C:\...` when joined. This is a pre-existing test bug unrelated to meshoptimizer.
- Reproduction: install meshoptimizer (`npm install`), run `node --test tests/map-assets.test.mjs`
  on Windows ÔåÆ ENOENT `C:\C:\...\assets\map\budgets.json`.
- Fix (not applied, for Codex): use `fileURLToPath(new URL(...))` instead of `.pathname`.

### 3.3 meshoptimizer dependency
- `meshoptimizer` is declared in `package.json` devDependencies (`1.3.0`) but was not installed
  in the working environment.
- `npm install` (documented procedure) resolves the `Cannot find package 'meshoptimizer'` failure.
- Verified on the G1.5a.1 worktree: after `npm install`, `map-assets.test.mjs` proceeds past the
  import and fails only on the Windows path bug above.

### 3.4 Withdrawal classification vs actual withdrawals
- `orderlyWithdrawal` in `runner.mjs` is set to `withdrawn.length > 0` (any group with
  `left === 'retirou'`). This matches `summary().lusitanos.withdrawn > 0`. Correct.
- `withdrawnMen` uses `summary.lusitanos.withdrawn` (men, not groups). Consistent.
- Distinction holds: `retirou` (ordered withdrawal) vs `fugiu` (rout) vs `escapou` (escaped).

### 3.5 Timeout vs incomplete
- `timeout` = `outcome === 'tempo'` (battle reached `maxTime`).
- `incomplete` = `driver.incomplete || outcome === null` (safety guard tripped or no outcome).
- Failed runs (`failed = true`) are excluded from all outcome/casualty statistics.
- In the O Vau run: 356 `tempo`, 0 `incomplete`, 0 `failed`. Classification is correct.

### 3.6 Pre-signal detection
- `firstDetection` is `null` for all 3000 O Vau runs. This is genuine concealment, not a
  strategy limitation: the band stays hidden in high-concealment cells until the signal, and
  Roman scouts do not enter spot range beforehand. `no-attack` (no signal) also shows 0
  detections across 500 seeds, confirming the band's positions are effectively concealed.
- Detection events (`descoberto`, `avistado`, `exposto`) do fire when a scout gets close;
  the metric correctly reports `battlesWithDetection = 0` rather than masking it as zero.

## 4. Findings summary for Codex (G1.5b notification)

| # | Issue | Severity | Affects convoy? |
|---|---|---|---|
| A | Roman column rear groups never leave the field (nav arrive threshold) | High | Yes ÔÇö escorts towing carts would stall the same way |
| B | Velite tactical-withdrawal destinations not reached (arrive threshold) | Medium | Yes ÔÇö any group using `retirar(x,y)` (e.g. cart repositioning) |
| C | Windows path bug in `map-assets.test.mjs` | Low (test only) | No |
| D | No scripted strategy wins O Vau (0/500 for all combat strategies) | Diagnostic | Indicates strategy weakness or balance; not a code defect |
| E | Pre-signal detection is nil (concealment works) | Info | Positive for convoy ambush design |

### Consequences for G1.5b convoy integration
- Convoy carts (G1 cargo) use `retirar(x,y)` and `tomar`/`queimar` orders. Issue A/B would
  directly affect cart towing and escort movement on the Vau grid. Codex should validate
  cart arrival logic against the same nav arrive threshold before implementing convoy on Vau.
- The G1.5b interface (`g15b.mjs`) is unchanged and ready; no interface incompatibility found.
- The `convoyMetricsFromContract` mapping and `readConvoyMetrics() ÔåÆ available:false` remain correct.

## 5. Diagnostic artefacts

- `tools/tactical-benchmark/diagnose.mjs` ÔÇö movement tracer (positions, orders, nav state, exits).
- `production/qa/evidence/diag-noattack-2.json` ÔÇö seed 2 no-attack full trace (not committed).
- `production/qa/evidence/diag-velite-2.json` ÔÇö seed 2 concentrated-attack velite stall trace (not committed).
- `docs/tactical/tactical-benchmark-o-vau.md` ÔÇö O Vau baseline report (committed).

## 6. Proposed regression tests for each correction

- **Issue A**: no-attack O Vau finishes `escapou` for seeds 1ÔÇô20; no Roman group remains on field
  with an active `mover` order after `maxTime`.
- **Issue B**: a Roman velite issued `retirar(x,y)` transitions to `manter` within 5 s of reaching
  the destination cell; no group stays on `retirar(x,y)` for >30 s without movement.
- **Issue C**: `map-assets.test.mjs` passes on Windows after replacing `.pathname` with
  `fileURLToPath(new URL(...))`.
- **Issue D**: document in the report; no code change.

## 7. Notification

This document is the handoff for Codex's G1.5b implementation. The G1.5b convoy metrics interface
(`g15b.mjs`) is unchanged and compatible. Convoy integration on the Vau should account for
Issues A and B before carts are ported to the grid.
