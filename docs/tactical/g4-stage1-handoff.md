# G4 Stage 1 — Planner contracts and O Vau anchors

The [G4 game design](https://github.com/AntonioSCosta/Sentinel/blob/f691373940b5c556b676b0d68cbf918abb368918/docs/tactical/g4-ambush-planner-design.md) defines the release criteria and the later playable planner. Stage 1 provides isolated JavaScript modules and headless tests. The running browser and simulator continue to use the existing G1.5b session.

## JavaScript boundary

- `preparation/vau.js` supplies the first mission and map adapter. It binds an engine-private `{version: 1, id, missionId, seed}` dispatch and declares the two O Vau anchors per preparation. `VAU_PREPARATION_TUNING` holds configurable costs, placement limits and effect parameters. Durations use fixed simulation ticks. For tests or playtest presets, pass a complete tuning record to `createVauPlanner`.
- `preparation/plan.js` creates the default Hold plan, validates an entire draft, loads plan JSON and accepts versioned edits. A successful edit returns a fresh, frozen plan. Refusals carry a stable `code` that clients can translate directly. A place edit uses `{kind: 'placeItem', tool, anchorId, groupId}`. Removing an item recalculates spend from the remaining items.
- Persist the canonical `plan` returned by the validator with JSON. The host persists the dispatch record separately and restores it before `readPlan`. Plan coordinates and authored anchors use integer ground decimetres. `resolvePlan` converts deployment to simulation metres and restores authoritative roster order. Its `launch` record is engine-private. Both opening orders and preparations are validated intent at this stage.
- `plannerSnapshot` is the versioned public projection for the reference client and future Godot presentation. It includes known friendly gates, briefing confidence, observed terrain-derived starting concealment, canonical plan, available anchors and spend. It omits the seed and hidden encounter state. The same rules can power a preview by testing a proposed edit without committing the returned plan.
- `validatePreparationOrder` checks version, shape, ownership in the validated plan and manual tool eligibility. The live encounter will consume these orders and perform range, contact, visibility and activation checks in Stage 2.

## Replay boundary

The version 1 replay record for the later encounter host consists of the canonical plan, resolved seed, map and ruleset versions, simulator revision, tuning digest, and authoritative inputs `{tick, sequence, commandId, command}`. Plan names, edit metadata and UI events stay outside gameplay fingerprints. Stage 1 provides canonical validated input and verifies that default placement yields the same G1.5b result. Tick recording and playback belong to the playable stages.

## Geometry checks

Both obstruction intervals lie outside the ford and gate approaches. Validation uses the cart movement module's existing asymmetric footprint and terrain sampler. For each interval the tests verify that infantry can reach the shoulder by the cart bed. The two withdrawal lanes approach existing friendly gate planes from inside the field. The shape validator checks the marker pocket and lane clearance on the baked navigation grid. Negative fixtures cover a forbidden ford interval, a marker in the cart track, a reversed lane and an enemy gate.

The O Vau test runs seeds 1, 2 and 3 to cover the three column variants. Each run checks the moving draft-team envelopes against the anchors and checks the six deliveries at the authorised crossing. A small second map exercises shared validation with its own roster, dimensions, preparation subset and blocked route.

```sh
node --test tests/tactical-preparation.test.mjs
npm test
npm run smoke
```
