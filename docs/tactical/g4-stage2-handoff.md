# G4 Stage 2 — O Vau playable slice

Serve the repository root and open `tactical-proto.html?map=vau&op=comboio&planner=g4&seed=2`. The O Vau convoy preparation screen also links to the planner. The default Hold plan is ready to start. Open the scout report, select a group, drag it or deploy it at an authored site, and assign an opening or a preparation. Save named copies locally and reopen them from the planner. The result screen can edit the current plan, retry it with fresh orders or watch the recorded raid.

## What plays

- **Road obstruction.** Assign a warrior group and keep it near the anchor. Arm only when a visible team is approaching. The JavaScript simulation applies a temporary factor to the first cart's accepted movement in the interval, with the original footprint, traffic and gate checks. The user still needs the G1.5b cargo orders to take or destroy cargo.
- **Marked withdrawal.** Assign one group and bring it into the marked approach. Select its existing friendly exit and withdraw. The local speed factor expires on contact, route change, lane exit or timeout. The existing carrying modifier still applies and the normal directional gate crossing decides the result.
- **Opening orders.** Hold, quiet approach and advance on the manual signal use the existing order path. An accepted live replacement cancels an outstanding opening for that group. The browser sends intent and draws the simulation's versioned observations.

The original western marker exposed the operator on the shoulder. In the initial play-throughs this drew the escorts in before the first cart entered the affected interval. Vau preparation map revision 2 moves that marker to the covered grove edge and retains the original road interval. Seed 2 now demonstrates the slowdown with the default Ursos deployment. The eastern site still exposes a marker to Roman reconnaissance. The scout approach is capped at 16 seconds and clearing requires two uninterrupted seconds in reach. Both limits are mission data. Seed 2 demonstrates the Roman scout clearing that site through the normal controller. G1.5b unit, cart, cargo and grading values are unchanged.

## Observation and replay boundary

The prepared session passes the existing cart frame with an opaque dispatch ID and filters current Roman observations against the simulation's line of sight. Audible horns carry no invisible source ID or coordinates. A hidden or missing attack target returns the same refusal. Observations of a cleared marker retain uncertainty until the band can inspect it. The debrief marks a scout as the cause only when the band actually observed the scout at the clearing. The client presents the native cargo and survivor totals and known preparation observations.

The simulation host retains private state and accepts versioned G4 activation orders alongside existing tactical orders. Repeating a command ID returns its first receipt. The replay header pins the prepared engine version, native convoy ruleset, validated plan, seed and tuning. A finished recording stores accepted external commands by simulation tick and sequence. Replaying reconstructs the session and lets the same simulation derive the opening orders and Roman decisions. Named plans are stored locally. The current raid recording is available from its after-action screen.

## Stage 1 review

The read-only review of [#59 at `cf8d851`](https://github.com/AntonioSCosta/Sentinel/pull/59) checked canonical JSON and atomic edits, the asymmetric cart envelope, shoulder access, existing gates and the separation between the public planner frame and private launch data. Its focused preparation, convoy, cargo and movement suite passed 35 tests. Stage 2 also compares per-tick troop and convoy fingerprints for the default plan on all three column variants. The seed-2 control reproduces a real G1.5b pickup from the centre cart and one bundle secured after orderly withdrawal.

## Benchmark handoff

The initial [#60 report](https://github.com/AntonioSCosta/Sentinel/blob/0c66f547e0963e3072f5fccfbfb548291f5c099c/docs/tactical/convoy-benchmark-report.md) recorded zero captures across six scripted strategies. At the [reviewed update](https://github.com/AntonioSCosta/Sentinel/commit/2bdce55796dbefaf33f7cc73809b93bfa63f5835), its cargo helper still reads `looseCargo` only. The mounted bundle IDs live in `carts[].bundles`, so its capture paths omit the ordinary immobilise → pickup-from-cart route. Some strategies are intentional controls with no capture objective. Start benchmark diagnosis with the visible centre-cart regression as a positive control. Trace the accepted order, cart immobilisation, mounted pickup, carrier, and gate exit before interpreting aggregate results. The playable slice uses production G1.5b contracts independently of #60.

```sh
node --test tests/tactical-prepared-vau.test.mjs tests/tactical-vau-convoy.test.mjs
node tools/e2e-tactical-g4-planner.mjs
node tools/e2e-tactical-vau-convoy.mjs
```
