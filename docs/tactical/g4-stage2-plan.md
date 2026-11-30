# G4 Stage 2 — First playable slice: implementation plan

Status: **plan only, no gameplay code yet.** Branch `claude/relaxed-darwin-9k1i6l`, stacked on #59 (`feature/g4-ambush-planner-stage1`, `cf8d851`). Not for merge into `main`. The [G4 design](./g4-ambush-planner-design.md) (#58) authorised Stage 1 only, so the names and numbers marked **needs approval** below are decisions for the maintainer before the first code slice.

Owner: Claude Code (the visual ambush prototype is assigned to it in `AGENTS.md`). OpenCode owns the benchmark adapter; the only shared surface is the contract in §4.

## 1. Goal and scope

One playable loop on O Vau, in the reference JavaScript client: **select → briefing → deploy → place → save → launch → adapt → withdraw → debrief → replay**. The default plan (Hold, zero items) launches immediately and plays exactly like G1.5b.

In: obstruction and marked withdrawal as the only functional preparations; manual signal releasing queued openings; Roman clearing of an obstruction; exact replay.
Out: screen, false trail, sling position (Stage 3 — the mission offers only two tools, so the validator never lets them be placed); balance changes; Godot; second map; campaign wiring.

## 2. Findings from the #59 review that feed this stage

No blockers: 881 tests and 429 smoke checks pass on `cf8d851`, and I re-ran a per-tick hash (groups, convoy snapshot, events, 1 500 ticks, seeds 1, 2, 3, 7, 11) of the default band on `main` and on #59 — identical. Follow-ups:

1. The G1.5b test compares only `convoyResult()` and the order log. Stage 2 adds the per-tick fingerprint (§7, T1) so a hook cannot drift unnoticed.
2. `retirar` does not yet carry `exitId` (`sim.js` builds `{type:'retirar'}` only); marked withdrawal needs it.
3. `validatePreparationOrder` trusts the plan it receives. The encounter host must pass only a plan that came out of `resolvePlan`.
4. `quietApproach` / `advanceOnSignal` destinations only need to be reachable; they may sit in the ford or near a Roman gate. That is legal in the design, so Stage 2 keeps it, but the preview warns instead of refusing.

## 3. Modules and paths

| Path | Change |
| --- | --- |
| `src/tactical/preparation/encounter.js` | **new.** Host: builds the session from `resolvePlan().launch`, owns the input log, command-ID dedup, opening/signal release, replay record, fingerprint, battle snapshot |
| `src/tactical/preparation/runtime.js` | **new.** Preparation states (`ready`/`armed`/`spent`/`cleared`), integer tick timers, the two effects, the Roman inspection query |
| `src/tactical/convoy-traffic.js` | `moveConvoyTraffic(..., strideFactor)`; default leaves `stride` untouched (multiply only when ≠ 1) |
| `src/tactical/cargo.js` or `sim.js` | `capSpeed` consults optional `battle.env.speedMul?.(group)` for the withdrawal lane |
| `src/tactical/sim.js` | `retirar` accepts a validated optional `exitId` (existing gate of that side, else `saida`); unchanged when absent |
| `src/tactical/proto/roman-vau.js` | optional `inspector` plug: a free scout with sight clears an armed obstruction after an uninterrupted interval |
| `src/tactical/proto/session-vau.js` | optional `preparation` option wiring the three hooks; absent ⇒ same code path as today |
| `src/tactical/proto/main.js`, `tactical-proto.html`, new `proto/planner-view.js` | planner panel and debrief; `src/i18n/catalogs/*` EN first, pt-PT with it |
| `tests/tactical-preparation-encounter.test.mjs`, `tests/tactical-preparation-hidden.test.mjs`, `tools/e2e-tactical-planner.mjs` | **new** |

Stage 1 files change only to export what the host needs; `VAU_PREPARATION_TUNING` values stay as merged.

## 4. Contracts (**needs approval** — names are illustrative)

- **Mission scope.** `createVauPlanner(dispatch, tuningWithOnlyTwoTools)`; anchors for other kinds drop out already (`plan.js` filters by tuning).
- **Input record** `{tick, sequence, commandId, command}`; `command` is an existing session command, `PrepOrderV1` (`activate`), or `{type: 'sinal'}`. A repeated `commandId` returns the stored result without effect.
- **Replay record v1** = canonical plan, resolved seed, map/ruleset versions, simulator revision, tuning digest, input records. Digest excludes plan name, revision and UI metadata.
- **Gameplay fingerprint** = hash over per-tick (groups, convoy snapshot, preparation states, events). Zero items + all Hold ⇒ equals the G1.5b fingerprint for the same seed and live orders.
- **Battle snapshot v1** = tick, own group frames, visible Roman frames and convoy frame (existing `convoyFrame`), own preparation states *as known*, affordances, visibility-filtered events. Never exposes the seed, hidden Roman state, clearing actor or inspection target.

## 5. Tick order and the two effects

Per tick, in this order: (1) apply accepted inputs by `sequence`; an order for a group replaces its pending opening; `sinal` releases remaining `advanceOnSignal` openings in group-ID order through the normal `command()` path; (2) runtime arms/expires from the pre-step state; (3) `session.tick()` — `step`, then the Roman brain, which now also runs the inspector on its existing 5-tick cadence; (4) record the fingerprint. Timers are integers.

- **Obstruction.** Operator arms with `activate` when active, free of contact and on the anchor. A 120-tick window watches for the first moving cart entering the road interval; that cart's stride is ×0.60 for up to 60 ticks, then the effect is spent. No new collision surface; stopping or capturing a cart still uses the convoy rules. A scout that sees the anchor, is unengaged and has no enemy in view clears it after an uninterrupted interval (**needs approval:** `inspectRange`, `inspectTicks`; proposal 12 m and 20 ticks, kept in the mission tuning, not hard-coded). Ties resolve by stable ID; no RNG draw is added, so convoy, temperament and combat draws are unchanged.
- **Marked withdrawal.** On an ordinary `retirar` with the anchor's `exitId`, the assigned group entering the lane gets ×1.15 for up to 80 ticks, applied inside `capSpeed` (so the ×0.75 carried-bundle factor still multiplies). Leaving the lane, a new order, rout or hostile contact ends it; one use.

## 6. Information hiding

The player sees `ready`/`armed`/`spent` only when knowable from own conditions. A hidden Roman clearing emits no event, sound, affordance change or actor ID; the marker stays at its last observed state until a player group sees the spot. The inspection decision reads Roman perception only (`sees`, `battle.vision`), never plan data.

## 7. Tests (written first, per slice)

- **T1 Convoy regression.** Per-tick fingerprint, default plan vs `createVauSession` direct, seeds 1, 2, 3 (all three column variants) and 7, 11; existing suites and `e2e-tactical-vau-convoy.mjs` unchanged and green; exact-once cargo and unopposed traffic.
- **T2 Replay.** Same plan + inputs ⇒ identical fingerprint and `convoyResult()`, across different render rates (tick loop is host-driven); duplicate `commandId` is idempotent; a replay of a save/load round trip matches.
- **T3 Hidden information.** Two runs with the same observations and different hidden Roman actors/activities (scout clears vs does not, out of sight) produce byte-identical snapshots, refusal codes and events; then diverge once the player group sees the spot.
- **T4 Effects.** Obstruction slows exactly one cart for ≤ 60 ticks on all three variants with live congestion and never blocks the road; cleared obstruction does nothing; operator leaving the anchor refuses arming. Marked withdrawal boost respects each end condition and the 0.75 carry factor.
- **T5 Openings.** Manual order cancels a pending `advanceOnSignal`; signal releases the rest in ID order; `quietApproach` starts at tick 0.
- **T6 Browser.** Chrome E2E: default plan starts without edits; place, save, launch, signal, withdraw, debrief, **Replay plan**, **Edit a copy**.

## 8. Slices (each its own commit, reviewable alone)

1. `exitId` on `retirar` + `speedMul`/`strideFactor` hooks, no behaviour change (T1 first).
2. `encounter.js` host with opening, signal release, input log, replay, fingerprint (T2, T5).
3. `runtime.js` obstruction + marked withdrawal (T4).
4. Roman inspector plug and snapshot filtering (T3).
5. Planner panel, debrief, replay/edit actions, EN + pt-PT strings (T6).

## 9. Benchmark coordination

Stage 2 neither reads nor waits on the benchmark. The shared surface is the `resolvePlan().launch` record, the public command path and `preparation: false` in the adapter, which stays false until Stage 2 is merged and re-verified. Tuning stays in `VAU_PREPARATION_TUNING`; **no balance value changes**.

The zero captures over 3 000 runs in #60 are unexplained, so they are no input to tuning. Leads for a separate diagnosis, none verified: the report contradicts itself (§3 has convoy results; a later section says metrics "cannot be measured yet" and `readConvoyMetrics()` returns `available: false`); `concentrated-attack` issues 2 orders per run and `no-attack` records 3 719 stuck groups; 20% of `full-ambush` orders are refused. These point at strategy agents and metric plumbing before game balance.

## 10. Decisions needed from the maintainer

1. Authorise Stage 2 under the design's "separate decision" rule, and approve the names in §4.
2. Inspection values (`inspectRange`, `inspectTicks`) and operator arming range.
3. Whether a stacked draft PR against `feature/g4-ambush-planner-stage1` may be opened (none exists).
4. Whether the replay record lives in the plan store or only in memory for Stage 2.
