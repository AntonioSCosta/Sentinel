# Sentinel G4 ÔÇö Ambush planner

Direction approved ┬À Stage 1 authorised

**Player promise.** Read the ground, make a plan with limited resources, then decide when to abandon it. A raid can go well because the band came home with supplies or kept supplies from Rome. Defeating the column is unnecessary. The player should want to return to the same field and try a different opening.

## 1. Playable baseline

The first mission is **Raid the convoy** on **O Vau**. Keep the 240 ├ù 180 m battlefield, 35 Lusitanians in seven groups, 66 Romans, three carts and six bundles. Keep the existing march, scouts, horn alerts, fog of war, convoy ledger, and physical crossing rules. The player can wait, take one opportunity, and leave. There is no mission countdown.

On current `main`, O Vau already has a formation placement screen, terrain-aware movement, a manual signal, direct tactical orders and a convoy after-action report. The work here adds reconnaissance, a budget, prepared positions and opening orders to that loop. The canonical laboratory is on `main`. Draft #55 describes the future preparation benchmark and has no runtime dependency. Readiness of the O Vau benchmark adapter is independent of the planner UI. [Reviewed main `7598658`](https://github.com/AntonioSCosta/Sentinel/commit/759865848fa4f35dd463c4376047fd8f4fc93d95) ┬À [Convoy handoff](./g15b-vau-convoy.md) ┬À [Preparation benchmark design](https://github.com/AntonioSCosta/Sentinel/blob/2b363716de3f3625b598c186b801eabbc7621209/docs/tactical/ambush-preparation-benchmark-design.md)

## 2. Player experience

```mermaid
flowchart LR
    A["Select battlefield and mission"] --> B["Read scout report"]
    B --> C["Deploy groups, place preparations and set opening orders"]
    C --> D["Start encounter"]
    D --> E["Observe, signal if useful and adapt"]
    E --> F["Withdraw and review"]
    F -->|Edit a copy| C
    F -->|Replay same plan and dispatch| D
    F -->|Choose another dispatch| B
```

| Step | What the player sees and does |
| --- | --- |
| **Choose** | Select O Vau and Raid the convoy. The selector is driven by map and mission records. One playable pairing is enough for the first release. |
| **Reconnaissance** | A map shows surveyed terrain, likely approach, cover, crossing and known withdrawal gates. A short scout report separates **Observed**, **Estimated** and **Unknown**. Example: ÔÇ£The road crosses the ford. Supply traffic is expected and scouts may precede it. Escort spacing and cart order are unknown.ÔÇØ Exact positions, timing, enemy route changes and formation rolls become apparent only through contact. The same dispatch always gives the same briefing. |
| **Deploy** | Use the existing seven-group formation and cover as a playable default. Select or drag groups. The roster shows role, headcount, whether their position begins concealed, and their opening order. A ground overlay shows legal deployment and known cover. An estimated scouting overlay uses public terrain and values, with no hidden variant or exact scouting threshold. |
| **Prepare** | Pick an item, preview legal locations and important restrictions, then confirm an anchor and assign a group. One small panel shows the five tools, budget remaining and what a preparation does. The selected marker shows its assigned group and effect area. Undo or remove an item for a full refund before launch. An unspent budget never stops launch. |
| **Order** | One opening instruction per group. **Hold** is the default. **Quiet approach** starts toward one reachable point when the encounter starts. **Advance on signal** queues one ground destination and waits for the player's manual signal. Show a direction or a short path preview. Starting concealed is determined by terrain. Direct battle orders supersede any pending opening. There are no scripted attacks on enemy IDs or automatic signals. |
| **Execute** | Keep the same camera and selected groups as preparation yields to live play. Observe the column and time the signal manually, or let it pass and withdraw. Read preparations through the terrain, local animation and selected-item states. Change ordinary orders at any time. Manual preparations use the selected item's local action. A group engaged in combat cannot operate one. |
| **Withdraw and review** | Use existing fallback and withdrawal commands. Before the signal, the band can use its existing quiet withdrawal. The report leads with surviving and lost Lusitanians, orderly exits, Roman survivors and cargo brought home, destroyed, delivered, recovered by Rome, still Roman-held, or left unclaimed. A short optional account shows which preparations mattered, with unknown causes omitted. The convoy grade stays available for diagnostics. |
| **Replay** | **Replay plan** starts from the same saved setup and dispatch with fresh live orders. **Edit a copy** keeps the original and opens its deployment, items and opening orders. **New dispatch** produces a fresh briefing and can reuse the plan as a draft after validation. Replaying a recorded encounter reproduces its live inputs too. |

Use a single battlefield view with a collapsible briefing above the roster and details next to the selected group or item. Keep the map uncluttered until a tool or group is selected. Markers need distinct shapes and labels as well as colour. The player can select groups, anchors and actions from keyboard-focusable lists. Keep English and European Portuguese labels in the existing localisation system. During combat, use brief local cues such as an icon changing state or a scout pausing over an object. Save the explanation for the selected item and after-action review.

## 3. Preparation economy

Start tests at **5 preparation points**, **3 placed objects**, one of each type per plan and one assignment per group. Every object has one designated group. A group used as an operator remains a normal combat group and can leave the position or take a different order. The effect may be forfeited. Points are reset per encounter. The scenario supplies caps, costs and tuning. There is no mid-battle spending, reassignment, refund or construction, and saved plans confer no bonus.

At O Vau, use a few authored candidate anchors per tool so common choices are quick and legible. The map defines a small area around each anchor for its placeable marker and its effect, plus a prevalidated approach where an operator must reach it. Multiple anchors should compete for the same good positions. The JavaScript validator owns legality. Previews reuse its results. The effect values and durations below are initial playtest settings at the simulation's existing 0.1 s step.

## 4. Five preparations

| Preparation and cost | Placement and activation | Simulation effect and limits | Roman counterplay and presentation |
| --- | --- | --- | --- |
| **Road obstruction ┬À 3** | Marked roadside anchor beside a short road segment with full cart clearance and a reachable shoulder. Keep it away from the ford crossing, entry and gates. Assign a warrior group. The player arms it while that group is active, on the shoulder and free of contact. It watches for the first moving cart entering the segment during a 12 s window. | That cart moves at 60% of its otherwise allowed speed while inside the segment, for at most 6 s. The effect expires on exit or timeout. It adds no collision surface and gives up after one cart. Stopping or capturing a cart still uses the convoy rules. | A Roman scout with sight of the marker can inspect and clear it before it takes effect. During the slowdown escorts stay free to screen or engage. Show a shoulder marker, a subtle change in cart pace, and a spent or observed clearing state. Avoid a barrier mesh across the cart track. |
| **Concealment screen ┬À 1** | Cover-pocket anchor in existing concealment with room for the assigned group's footprint. Deploy that group in the pocket. The effect starts at launch and ends on detection, leaving the pocket or the signal. | Apply a 0.80 factor to ordinary Roman sight range against that group while eligible, bounded by the existing close-contact floor. No bonus for neighbours and no return to hidden once exposed. | A scout approaching close or coming into contact still reveals the group and can sound the normal horn. Show a small cover marker and a selected-group concealment cue. The overlay describes relative concealment and never promises invisibility. |
| **False trail ┬À 2** | Reachable shoulder pocket clear of the cart corridor and distinct from the intended engagement point. Any group can operate it from the pocket while active and free of contact. The player triggers it once. | Emit a local false contact at the anchor, lasting up to 8 s. An eligible nearby unengaged scout or skirmisher may investigate. At most one group diverts. It uses normal navigation with a bounded search, then resumes its task. No phantom unit, real enemy coordinates or horn event comes from the cue itself. | Close escorts, engaged troops and groups reacting to a real visible enemy keep their duties. An already-alerted group ignores the cue and stays with its current duty. A group that actually discovers the player reacts normally. Show a short local sound/marker and visible movement if observed. A spent marker does not confirm that anyone heard it. |
| **Prepared sling position ┬À 2** | Authored firing shelf with passable standing room for an assigned slinger group. The group starts in the pocket and loses the position benefit if it leaves or breaks before using it. | Its first legal volley from the pocket deals 15% more normal volley damage. It spends normal ammunition and uses the existing target, line of sight, cover and damage roll. No extended range, extra attack or guaranteed casualty. | Romans can stay behind cover, approach outside the firing line, or drive the slingers off. Mark the station and briefly distinguish the spent volley when visible. Display the normal shot and casualty feedback. |
| **Marked withdrawal ┬À 2** | A short authored infantry approach inside the field that leads toward one existing withdrawal gate. Show the gate and the route before launch. Only the assigned group can benefit. It must enter the approach on an ordinary withdrawal using that gate. | One use. Apply a 1.15 multiplier to that group's existing withdrawal movement within the lane for up to 8 s, subject to the usual movement rules. A carried bundle still multiplies speed by 0.75. Leaving the lane, changing orders, rout or hostile contact ends the benefit. The gate, crossing and cargo accounting follow G1.5b. | Romans can contest the lane or force a change of route through normal movement and contact. No protection in melee and no new exit. Show sparse in-world marks and a selected-group route overlay. Indicate contest only from known threats. |

All durations, clear distances, response caps, speeds and damage multipliers are mission tuning. The obstruction, concealment and sling bonuses have separate consumers. Bonuses of the same type never stack. All active interactions require a real on-field group. Passive bonuses end if their physical conditions fail. The player can reclaim unused supplies only by editing the next plan under the same budget.

**Why bring different tools?**

- **Take a bundle from the middle.** Obstruction and marked withdrawal cost 5. Wait for the carts to separate, immobilise one through existing orders and extract a single bundle. An early scout can spoil the road opening, leaving only the fallback plan.
- **Draw away the screen.** False trail, concealment and sling position cost 5. Keep one group concealed while a nearby scout or skirmisher investigates and a slinger position discourages a visible escort. Tight escort spacing makes the cue less useful.
- **Deny supplies quickly.** Concealment, sling position and marked withdrawal cost 5. Choose a short engagement with a destruction objective and a live exit. This gives up cart separation for a safer break.
- **Raid the rear.** Concealment and marked withdrawal cost 3. Leave the lead alone and preserve warriors for a late opening. A missed window leaves fewer targets, and the best exit may change under pressure.
- **Read the field first.** Deploy a credible zero-point plan. It provides a useful control and stays playable when the terrain and timing already offer an opening.

## 5. Roman reactions and counterplay

Extend the existing local O Vau Roman controller. It already handles ordinary sight, horns, cautious/aggressive behaviour, help for neighbouring troops and convoy escort priorities. Use existing vision and terrain queries for actual detection and a bounded local inspection or investigation order. An inspection requires line of sight, range, an eligible group and a short uninterrupted work interval. Give visible combat and escort tasks priority over preparations. A scout may look or clear when free. The cue alone does not update real enemy contacts. Responses end on timer, blockage or new contact, and a group returns to its normal order. Keep the same deterministic decision cadence. No omniscient obstacle scan, reinforcement or additional pursuit layer is needed.

Keep the player's view filtered separately from Roman perception. A player's own object can show **Ready**, **Armed** or **Spent** when its state is knowable. A hidden enemy clearing it produces no remote warning, live actor ID or sound. If the player checks the area later, show the observed result. Only show activation failures arising from the group's own conditions or observations. The standard scout/horn rules continue to apply when people see real troops. A decoy can fail without a notification.

## 6. Simulation and presentation contracts

### Authored maps and validation

A versioned map record exposes terrain and the existing path queries, deployment regions, concealment, roads, actual gates, and preparation anchors tagged by supported type. An anchor gives a stable ID, ground position, footprint or effect region, and optional typed references to a road interval, operating position or existing gate. A mission record selects the map, roster, dispatch/briefing generator, available mechanics, budget and tuning. O Vau is the first content adapter. A second map implements these records rather than adding a conditional to the planner. Missing supported anchors simply remove that item from the mission.

The same JavaScript validator handles preview, edits, save/load and launch. Verify versions, scenario/roster IDs, finite snapped positions, full group and object envelopes, terrain, reachability from deployment, road and gate clearance, unique assignments, overlap, caps and total spend. Existing fixed-step placement checks remain the starting point. Withdrawals and cart traffic keep normal occupancy. Test any shared road segment across all existing O Vau column variants. Reject invalid edits without spending points or moving the group. Start validates the entire plan atomically. A warning can call a legal opening exposed or likely contested based on public information. It must not disclose hidden enemies.

### Versioned commands and state

Illustrative payloads. Names and numbers need approval before implementation.

```ts
type PlanV1 = {
  version: 1
  id: string
  revision: number
  name: string
  map: { id: string; version: string }
  missionId: string
  rulesetVersion: string
  dispatchId: string
  groups: { id: string; at: GroundPoint; opening: Opening }[]
  items: { id: string; kind: PrepKind; anchorId: string; groupId: string }[]
}

type GroundPoint = { xDm: number; yDm: number } // integer decimetres in saved inputs
type PrepKind = 'obstruction' | 'screen' | 'falseTrail' | 'slingPosition' | 'withdrawalMark'
type Opening =
  | { kind: 'hold' }
  | { kind: 'quietApproach' | 'advanceOnSignal'; to: GroundPoint }

type PlanEditV1 = {
  version: 1
  planId: string
  expectedRevision: number
  edit: MoveGroup | SetOpening | PlaceItem | RemoveItem
}

type PrepOrderV1 = {
  version: 1
  type: 'preparation'
  group: string
  kind: 'activate'
  target: { kind: 'preparation'; id: string }
}
```

`MoveGroup` sets a roster ID and ground point. `SetOpening` sets that ID and an opening. `PlaceItem` has kind, anchor and group; JavaScript allocates its stable ID. `RemoveItem` has prep ID. The authoritative mission supplies budget, costs, footprints, tuning and roster role/headcount. The plan stores editable intent. It cannot grant itself points, terrain, concealment, combat effects or new groups. `withdrawalMark` requires an ordinary withdrawal to its existing gate. For an individual withdrawal, G4 lets the player select a known friendly gate on the map. Translate that choice to an optional validated `exitId` on the existing `retirar` order for this mission. Quick withdrawal keeps the current nearest-gate rule. Quiet band withdrawal remains available. An in-field fallback is never extraction.

The mission host owns a durable dispatch record so same-dispatch saves reload the same seed and public briefing after a restart. Store editable plans locally as schema-validated data. Loading a save with unsupported versions shows a clear compatibility reason and keeps the old file. No gameplay RNG, live position, hidden roster, cargo or granted success goes in the editable plan. Provide a separate immutable replay record with the exact validated plan, resolved seed, map/ruleset versions, simulator revision, tuning hash and tick-stamped inputs. Resolve actual effect data from the canonical config. Canonicalise group and preparation records by stable in-plan IDs. Plan names, editor revisions and UI metadata are excluded from the gameplay digest. The local plan store persists and duplicates plans independently of campaign saves.

### Tick ordering and client boundary

The optional preparation adapter creates encounter state before the first tick. Map initial orders to existing session commands. Before each G4 tick, JavaScript applies accepted input in host-assigned sequence; later duplicate delivery of a command ID returns the prior result. A manual replacement cancels a pending opening. An accepted signal releases the remaining queued advances in stable group-ID order before movement, using the ordinary order path. Tick timers decrement in integers. Effects are consulted at the actual rule application point: vision, one volley, cart stride, or withdrawal stride. Existing simultaneous damage, rout, movement crossing and cargo commit order stay in place. Roman preparation reactions see only authorised observations and run on the existing Roman cadence after the battle step. Equal candidates use stable IDs. Default to deterministic rules for preparation. Any future reconnaissance randomness uses a versioned, independently seeded stream, leaving convoy, Roman temperament and combat draws unchanged. With the same seed, placement and live orders, a G4 plan with no objects and all groups on Hold produces the same gameplay fingerprint as G1.5b.

A versioned, JSON-safe planner snapshot carries public map/briefing, own groups, budget, editor revision, known anchors and validation codes. A battle snapshot carries tick, own preparation states as known to the player, legal/apparent affordances, and visibility-filtered events alongside the existing visible group and convoy frames. Hidden enemy state, including exact investigation targets, stays inside JavaScript. Hidden and missing targets are indistinguishable at the public command boundary. O Vau uses metres on the ground X/Y plane. Godot and Three.js map it to X/Z in their views, interpolate poses and localise display labels. Neither calculates legality, detection, damage, cart motion, cargo nor exit results. Clients can run against the same authoritative headless fixture and command log. Keep Godot behind its separate client adoption gate.

The final G1.5b `convoyResult()` stays frozen and unchanged. A G4 debrief can wrap it with known preparation events and a reference to the saved plan. The lab uses an internal event stream for analysis. Its strategy agents use the same limited player observations and commands. Sum each terminal cargo row's `quantity` once, count orderly Lusitanian withdrawals from `exitId` and `survivors`, and retain the native grade. `finishTick` is raid duration. Report treatment-minus-control transit times at named landmarks only when both paired runs have crossings; show missing crossings separately. Leave a general convoy-delay value unavailable.

## 7. Benchmark and playtest plan

Use #52's canonical lab and coordinate with OpenCode's in-progress O Vau adapter. Feed the same validated plan to the playable session and the headless driver. Keep capability `preparation: false` until a tested implementation exists. Use the #55 metric categories to compare preparation spend and diversity, accepted and refused orders, opening revisions, first detection and ordering latency, triggers, clearings and reaction latency. Define a tactic replan as a change of order category, target or destination after its opening starts; exclude duplicate inputs. Track casualties, orderly withdrawals, native grade and each cargo state, plus failed and incomplete runs. Include seed, layout, dispatch, ruleset, tuning and plan digest in every result.

Compare matched zero-point, low-cost and full-budget plans over fixed seeds covering all three layouts, with paired high-risk and low-risk deployments. Compare lead-, centre- and rear-cart openings, obstruction on the lead cart versus a matched control, and repeated cheap preparations that aim to stall traffic. Keep scripts on the public observations available to the player. Flag a plan for review if, within a layout in the test matrix, it achieves success or major on more than 80% of runs and matches or beats alternatives on Lusitanian losses at comparable cost. Treat the cutoff as a playtest triage value. Report capture and destruction separately, distributions across layouts, and cases where each of two contrasting plans is preferable. For this single-map MVP, the cross-map checks in #55 become relevant once there is another authored map. A diagnostic run cap never ends a player's mission.

### MVP playtest and release criteria

| Criterion | Evidence to collect |
| --- | --- |
| **Planning improves the raid** | Give each participant a matched pair of O Vau dispatches, one with zero preparation points and one with the proposed budget. Keep briefing, deployment, opening orders and live controls available in both. Counterbalance the order of conditions and rotate the layouts to reduce learning effects. After each run, ask how meaningful the decisions felt on a seven-point scale and which version they would choose to replay. Record an example of a decision that changed, time spent planning, and casualties and cargo separately. Initial target: a median gain of at least one point and a majority choosing the prepared version. If the improvement comes only from easier wins, revise and repeat the comparison. |
| **Observable failure makes sense** | Test a scout clearing a marker in sight, an operator leaving a pocket and an activation outside its valid position. Ask players to explain the visible cause and name a plausible next action. Initial target: at least 80% correctly identify the observable cause across these prompts. For an unseen clearing or investigation, show the last observed state with uncertainty until it can be checked. Headless and browser tests compare two states with the same observations and different hidden actors or activities. Planner affordances, refusal reasons, markers, audio and available debrief cues must be indistinguishable until the observation changes. |
| **Different approaches are worth trying** | Run paired lead-, centre- and rear-cart openings, capture and destruction plans, and a low-cost withdrawal-focused plan over the same seeds, layouts and starting deployments. Compare cargo secured, destroyed and delivered, orderly withdrawals, losses and preparation spend. At least two materially different plans must have a reproducible favourable case, including a centre- or rear-cart approach. Rework any opening that meets the dominance flag above or consistently matches or exceeds both rear and centre on gains and survival across all three layouts at equal cost. Players should be able to explain the trade-off in the favourable cases. |
| **Preparation stays quick** | The default plan must validate with Hold on every group and zero items. After selecting the mission and opening the briefing, Start is immediately available with no required edit, placement or confirmation. In the first-time usability pass, time from briefing to launch for a player choosing to make a meaningful change. Initial target: a median of two minutes or less, with no facilitator intervention. Track the share that abandons setup and where it happens. |
| **The simulator and reference client stand on their own** | Run the headless Node suite and the complete browser/Three.js planner loop without a Godot install, project or bridge. Run save/load, live overrides, withdrawal, result reconciliation and exact replay against the same versioned JavaScript contracts. This is the G4 release gate. If a Godot host exists, run the same fixtures there as an additional client compatibility check. |

These thresholds are initial playtest decision points. Keep the values in the playtest protocol and adjust them from evidence. They have no effect on tactical grading.

## 8. Stages and acceptance

| Stage | Delivery and acceptance | Relative size |
| --- | --- | --- |
| **1. Fit and validate** | Author O Vau anchors on the existing nav, cart and gate data; prove draft-team and infantry clearance. Define map/mission and JSON contracts, including a small synthetic second-map test fixture. Show the same valid plan and stable briefing on reload. Reject out-of-bounds placements, blocked paths, duplicate IDs, unknown versions and overspend. Verify launch rejects invalid state with no partial mutation. | Medium |
| **2. First playable slice** | Wire the JS adapter and browser reference through select, briefing, deploy, place, save, launch, adapt, withdraw, debrief and replay. Implement road obstruction and marked withdrawal first to test cart pace and escape. A player can play the existing no-preparation route, and manually alter a pending opening without it firing later. | MediumÔÇôlarge |
| **3. Five-tool MVP** | Add screen, false trail and sling position under the same budget and commands. Verify each tool's trigger, expiry, invalidation and Roman response with a headless fixture. E2E includes a scout spoiling a preparation, a plan that succeeds with Roman survivors still on the field, and repeatable plans for both capture and destruction. The full team still has to clear the authorised delivery gate and live carriers must physically withdraw to receive cargo. | MediumÔÇôlarge |
| **4. Replay, balance and presentation validation** | Apply the MVP criteria above using the headless simulator and browser reference client. Replay the same plan and live log at different render rates. Run unit tests, smoke and convoy E2E. Verify existing deterministic fingerprints, exact-once cargo and unopposed traffic. Compare the same fixtures in Godot when a host is available. | Medium |

Ship the MVP once a first-time player can explain the cost of their chosen preparation, see or infer the counterplay when it becomes observable, change course under pressure, and return from the report to edit or retry a named plan. The default plan is launchable immediately. Player-facing quantities in the report reconcile with the frozen result. No compulsory objective prompts, grade bars or exact enemy timetable.

## 9. Risks, exclusions and approvals

- **Road stall or lead-cart exploit** ÔÇö Highest gameplay risk. Make the slowdown positive-speed, one-cart and finite. Test every authored site with live physical congestion and all column layouts, including scouts clearing it and combined prep. Keep the existing authorised gate geometry and collision envelope.
- **Unreadable or unsatisfying counterplay** ÔÇö State clearly what is observed. Players should understand why an object was found or a cue ignored when evidence exists. During playtests compare what they infer with actual event traces. If there is no clear use case for a tool, adjust its cue, anchor or cost before expanding the rules.
- **Opening instructions feel like automation** ÔÇö One instruction and a manual signal leave timing and target choice with the player. Avoid chains, blocking prompts and hidden commands. Preserve live selection and immediate override.
- **Fog or replay drift** ÔÇö Shared validation, a public snapshot projection, versioned seeds/configuration, stable ordering and replay fixtures protect the contract. Older plan files can remain viewable even if their version cannot run.
- **Authoring burden** ÔÇö A few hand-tested anchors offer readable choices and predictable clearance. A small fixture exercises portability while O Vau remains the only shipping map for G4.
- **Scope** ÔÇö Defer a terrain editor, freeform construction, permanent roadblocks, new combat or pursuit systems, campaign resources, shared online plans, Steam Workshop and other shipping maps. The Godot client consumes the same contracts under its separate validation. Existing art and temporary, readable in-world markers are sufficient for the first playtest.

The five-tool lineup, provisional 5-point/3-object limits, authored anchors, one opening order per group, local plans, deterministic replay and JavaScript simulation authority are approved. Current implementation authorisation covers Stage 1 only. Subsequent stages need a separate decision. Balance values remain provisional.
