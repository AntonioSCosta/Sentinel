# Sentinel G1.5b — Roman supply convoy

Approved design · 29 November 2026

## O Vau baseline

G1.5b adds a supply raid to the existing O Vau battle. The Lusitanians are outnumbered **66 Romans to 35 Lusitanians**. A player can let most of the column pass, seize or destroy supplies from an isolated cart, and withdraw while the Roman escort is still capable of fighting.

The G1.5a checkpoint supplied for review has a **240 × 180 m** battlefield, approximately **10 Roman groups** and **7 Lusitanian groups**. It already has deterministic terrain-aware pathfinding, formation movement and congestion, Roman scouts and horn alerts, local reactions, simulation-authoritative visibility and concealment, animated 3D troops, three graphics quality settings, and **827 passing tests** at that checkpoint. G1.5a.1 is improving camera controls, formation movement, terrain visuals and multi-selection. The checkpoint source and its test results were unavailable for direct inspection during this revision. The composition below preserves the supplied rosters. Exact group ordering and code interfaces are handoff checks.

## G1.5b — minimum playable convoy

### Column composition and placement

Keep all 66 Romans in their existing groups, including scouts and the groups that provide horn alerts and local responses. Keep all 35 Lusitanians in their seven existing groups, with their current roles and deployment options. Carts and their visual teams add zero soldiers. Assign escort duties to existing groups without splitting or moving soldiers between groups.

| Column position | Proposed insertion in a ten-group march | Use in play |
| --- | --- | --- |
| Forward supply cart | After the third marching group, behind the existing scouting and lead element | Reaching it early gives the player more time to withdraw but exposes the raid to the forward escort. |
| Centre supply cart | After the fifth marching group | The existing groups immediately ahead and behind provide local coverage. The cart can become isolated if one of them reacts to a nearby threat. |
| Rear supply cart | After the seventh marching group, ahead of the existing rear element | Offers a later opening after the lead has passed. The player has less road left before delivery. |

Insertion ordinals are provisional. Map them to the checkpoint's actual march slots and leave the scouting pattern intact. Use the adjacent existing groups as the first candidates for escort assignments. Validate three carts along the full road, including deployment spacing, turns, the ford if it lies on the route, and the delivery boundary. A **4 × 2 m** placeholder footprint is a starting point for that check. Adjust footprint or insertion slots first. Bring back a two-cart alternative for approval if three cannot fit without compromising the existing formations or making the road unreadable.

Each cart starts with two independently recoverable bundles. Proposed manifest for the authored raid has two provision bundles forward, one provision and one equipment bundle in the centre, and two equipment bundles in the rear. Bundles have equal weight for grading. Show identifiable cargo on visible carts so the player can choose what to take. Report actual bundle types and quantities. Campaign resource conversion belongs to the later integration.

### A raid on the column

**Approach and timing.** Use existing scout detection, cover, concealment and horn alerts. There is no 240-second limit and no replacement global countdown. The convoy moves while the player waits. The opportunity closes when supplies leave through the Roman delivery gate or the player withdraws. A patient player can wait past five minutes in cover and attack a later cart if it is still within reach. Use the arena's existing time controls for presentation. Automated runs have a watchdog for diagnosing stalled fixtures, with no effect on player results.

**Road movement and blockage.** Each cart follows the existing Roman route at a speed compatible with the actual column pace. Use a fixed longitudinal gap between cart footprints and process carts front to rear in the existing simulation tick. Clamp each cart's advance to the space available after the one ahead has resolved. An immobilised cart stays in its slot and blocks followers on that route. The lead portion can continue. Use existing formation occupancy and pathing rules around carts. A cart yields to a formation already occupying its lane, and attached escorts use march slots outside the cart footprint so ordinary marching does not create a mutual wait. Infantry uses existing paths and traversable space, including room alongside the cart where it fits. There is no cart overtaking, lateral bypass, repair or removal in this stage. A jam can last until the raid ends. It creates access to cargo only if the player can deal with the escort, and by itself earns no tactical success.

**Stop, take or destroy.** A warrior group can deliberately immobilise a cart from contact after a short uninterrupted action. A stationary cart, including one halted behind a blockage, can be looted or its bundles destroyed. Timed actions use a selected active group, a visible valid target and the simulation's reach, hostile contact and visibility rules. A nearby active guard with line of sight can contest the action. Leaving reach, being contested, rout, death or a new order cancels it. A cart has one interaction slot for all attached bundles. A loose bundle has one slot of its own. The group working on a bundle pauses its current movement. While at least one valid interaction is in progress, a halted cart held by that action stays stopped. Otherwise a mobile cart resumes when the road and escort response permit.

| First-playtest tuning | Provisional value |
| --- | --- |
| Cart immobilisation | 4 uninterrupted seconds at contact by one active, unengaged warrior group |
| Take one bundle | 4 uninterrupted seconds near the stationary cart or dropped bundle |
| Destroy one bundle | 3 uninterrupted seconds under the same local control rules |
| Roman recovery | 4 uninterrupted seconds to secure an abandoned cart or recover a loose bundle |
| Carrying capacity and speed | One bundle per group at 75% of that group's normal movement speed |
| Reach, guard radius and road spacing | Set from actual formation footprints at handoff and use the same values for validation and visible cues |

**Roman response and recovery.** Use the nearest available designated escort and the existing local reaction cadence to face or engage an observed attacker and protect the threatened cart. Break equal-distance ties with stable group IDs. The lead continues if its route is clear. A guard stays near a stranded cart when able. Existing scouts and horn alerts can bring nearby troops into the response through their established rules. G1.5b adds no separate pursuit policy. If a cart's designated escort is unavailable through death, rout or exit and no active Roman guard is locally assigned, abandon the cart and stop it. An assigned guard can later secure an uncontested abandoned cart. Attached bundles remain on the cart and can travel if it is mobile. A guard can also recover a loose bundle, bringing it under Roman control and ending competition for that item. Securing an immobilised cart protects its remaining bundles and leaves the physical blockage in place.

**Withdraw with the cargo.** Either use a marked Lusitanian exit explicitly or use the existing route-to-exit order if it can select a reachable exit. Resolve reachability through the authoritative pathfinder. An active group must physically cross the exit outside hostile melee contact to withdraw in good order. The carrying speed penalty applies along the whole route. If the carrier routs or dies before it crosses, it drops the bundle at its last valid on-field position. A player can also drop a bundle deliberately to regain movement speed. Falling back inside the map preserves the option to raid again and never secures supplies. Crossing in good order secures that group's load and removes it from the battle.

### End conditions and outcomes

The raid ends when no active Lusitanian group remains on the battlefield. A group that has routed cannot secure cargo and remains a living survivor if it has not died. When the last cart delivers or all bundles otherwise reach terminal states, combat and withdrawal can continue. The player can still lead surviving groups out. Quietly leaving with the band after the convoy passes is a valid outcome. Results do not depend on elapsed time and are finalised only once.

Consider a discreet **End raid** action in the existing command interface. Offer it only when there is no hostile contact, no cargo objective still reachable by any remaining group, no carried bundle awaiting extraction, and every remaining active group has a safe, reachable exit route under the simulation's current rules. If the checkpoint cannot establish those conditions reliably, use ordinary withdrawal. The option issues normal withdrawal orders and keeps the battle running through real exit crossings. If contact returns or a route becomes unsafe, continue resolving ordinary tactical danger and keep the result pending. The action never grants unextracted loot or turns routed groups into orderly withdrawals.

At close, intact bundles attached to Roman-controlled carts are recorded as Roman-held. Intact bundles on abandoned carts or on the ground are unclaimed. A Roman delivery requires a cart to clear the tagged Roman gate with its cargo under Roman control. A Roman group leaving by itself delivers no bundles.

Keep the grade internal. The thresholds below are initial playtest values. Confirmed denial counts intact bundles secured through an exit plus destroyed bundles. Record orderly withdrawal by men, using the deployed 35 as the denominator. A bundle counts once even if it changed hands before its final disposition. Keep all grading thresholds and action durations in versioned scenario tuning. Freeze the effective values for each raid and replay so balance changes preserve earlier results.

| Internal outcome | First matching condition |
| --- | --- |
| Major success | Deny at least four bundles and withdraw at least 24 men in good order. |
| Success | Deny at least two bundles and withdraw at least 18 men in good order. |
| Limited success | Deny at least one bundle and withdraw at least one man in good order. |
| Withdrawal | Withdraw at least one man in good order with no confirmed denial. |
| Failure | No one withdraws in good order. Record destroyed cargo and surviving or routed men in the result. |

Preserve O Vau's existing visual direction. Use its existing world markers or selection interface for cargo and exits. Show interaction progress or a blocked reason only while the player is acting on the target. Use the existing visibility rules. At battle close, report supplies brought out, cargo destroyed, and what Rome delivered, recovered or still holds. Account for unclaimed cargo and show losses, the men who withdrew in good order and the surviving Roman force. Keep scores, automatic tactical advice and objective notifications out of the battle view.

### Player strategies

| Approach | What makes it viable | What the player risks |
| --- | --- | --- |
| Wait for the rear | Stay concealed until the scouts and lead have passed, then seize an exposed rear bundle and leave. | The cart may deliver before the group can reach it. |
| Divide the escort | Reveal one group where it can draw an existing local response. Use a second group to approach an exposed cart. | A horn alert can widen the Roman response, and the visible group needs a safe route out. |
| Stop the column locally | Immobilise one cart and work on a following cart while the road compresses the remaining convoy. | Roman guards can hold the stalled section. The blockage alone contributes nothing to the result. |
| Destroy and leave | Destroy exposed bundles and withdraw at full speed. | Destruction denies the supplies to Rome without bringing resources back. |
| Carry with a screen | Take two bundles with two groups. Leave a third to delay contact while the carriers head for an exit. | The screen risks casualties, and slow carriers can still be cut off. |
| Split withdrawals | Use separate reachable exits when the escort responds on one side. | Teams cannot easily support one another. A lost carrier leaves a recoverable bundle on the field. |

## Integration with the existing simulation

Add convoy entities, commands and a battle-end policy to the existing G1.5a.1 tactical simulation. The current formation, navigation, combat, visibility and Roman controller remain authoritative. Keep convoy-specific state scenario-gated. Existing patrol scenarios retain their rules, outcomes and replay behavior. Confirm interface names against the checkpoint before selecting modules or file paths.

Use a single authoritative cargo ledger. Carts reference cargo through that ledger, and views read from it. A cart or bundle target is a typed reference such as `{ kind: 'cart', id }` or `{ kind: 'cargo', id }`. Multi-selection sends at most one actor per action. If the existing command surface sends an ambiguous selection, choose the nearest eligible actor with a stable group-ID tie-break and keep the others' orders. Use a free carrier slot when selecting a group to take cargo.

Insert convoy phases into the existing tick according to the following precedence. Preserve the checkpoint's ordering for existing systems wherever the new scenario allows.

1. Accept normalised player commands by simulation tick and ordinal. Use the existing Roman controller's current visibility and local combat evidence to set orders. Resolve cart spacing within the movement phase using the existing occupancy contract.
2. Apply combat and resolve eligibility. Cancel interrupted interactions and drop cargo from groups that rout or die. Resolve abandoned carts when their local protection is lost. A group that routs on an exit tick drops its load before the crossing can secure it.
3. Advance valid interaction timers and commit completions in stable order. Resolve delivery and retreat crossings after cargo transitions. A valid pickup that completes on the same tick as delivery takes precedence, provided the cart still meets the stationary requirement. Apply one final disposition per bundle.
4. When the raid ends, freeze a versioned result. Repeated reads or finish calls return the same result without adding a second event or applying another reward.

Keep the existing seeded combat stream and its draws for legacy scenarios. Use stable ordering for decisions that need no randomness. Only seed a separate stream if the convoy starts choosing a layout or reaction randomly. Keep render frames, graphics quality and locale outside simulation decisions. Integer ticks drive actions. Hash discrete state exactly and compare positions at documented precision where runtime precision differs.

### Proposed records

| Record | Minimum fields and invariants |
| --- | --- |
| `ConvoySetup` | `rulesetVersion`, battlefield and route identifiers, seed, effective deployment, delivery and withdrawal exit IDs, cart slot definitions, manifest and effective tuning for all grade thresholds and interaction timings. Freeze these before the first combat tick. |
| `CartState` | Stable ID, route slot and progress, authoritative footprint, mobility, Roman or abandoned control, blocker ID and assigned existing group IDs. A cart is never a group in the casualty roster. |
| `CargoBundle` | Stable ID, origin cart ID, type and quantity. Exactly one state at a time. Live states are `onCart(cartId)`, `carried(groupId)` and `dropped(position)`. Terminal states are `secured(exitId)`, `destroyed`, `delivered`, `romanRecovered`, `romanHeld` and `unclaimed`. |
| `CargoAction` | Actor ID, typed target, action kind and integer progress ticks. One active action per actor and at most one per cart or dropped bundle. |
| `ConvoyResult` | Contract and ruleset versions, encounter identity, seed, finish tick and reason, internal grade, rows keyed by manifest bundle ID, and rows keyed by starting group ID. Include exit evidence for secured cargo and orderly withdrawals. Each group's initial men equal deaths plus survivors by terminal disposition. Report on-field living groups explicitly. Derive totals from those rows and the frozen manifest. |
| `ReplayInput` | Setup identity and version, seed, effective deployment and normalised commands in `(tick, ordinal)` order. Recompute Roman intent with the versioned controller. |

The standalone raid produces **one immutable result and no campaign mutation**. A future caller can grant rewards exactly once by matching encounter identity and manifest, counting only `secured` bundles, and recording the result receipt with the resource and casualty changes. The surviving Roman force is carried forward from the original roster minus actual deaths, including Roman groups still on the field, groups that escaped and any undeployed reserves. It can keep its identity as a reduced convoy or regrouping unit. Tactical success never implies removal of living troops.

## G1.5a.1 handoff dependencies

The revised design is approved. The next task is implementation Stage 1, which is limited to checkpoint fit, interface verification, cart placement and baseline fixtures. It starts once Claude's G1.5a.1 checkpoint is available. The approval recorded here authorises the design document only.

| Checkpoint dependency | Confirm against the actual build |
| --- | --- |
| O Vau field and existing column | Freeze the checkpoint ref and verify map dimensions, rosters, group order, road direction and exit geometry. Measure unopposed road transit over representative seeds. Validate cart fits at spawn, turns, narrow ground and the exit. |
| Movement, pathing and congestion | Identify the route and occupancy queries, order and speed interfaces, and phase where a parked footprint can participate in existing movement. Confirm foot access to each stationary cart and reachable loaded retreat routes. |
| Roman scouts, horn and local reactions | Identify the existing sighting, alert and target-order hooks. Add only local cart protection and recovery decisions. Verify what happens when a designated escort is unavailable. |
| Visibility, camera and multi-selection | Confirm authoritative visibility for cart targeting and the display adapter's world transforms, hit testing, zoom readability and command dispatch. Test one cargo action with several groups selected. |
| Tick and replay | Capture the actual fixed step, patrol ordering, result lifecycle and seed handling. Run the checkpoint suite and preserve representative patrol traces. Treat 827 as a reported G1.5a checkpoint count. Establish the G1.5a.1 count at handoff. |

## Interfaces for parallel work

Use the Stage 1 checkpoint ref and O Vau route for both handoffs. Confirm scale, pivot and fit with FreeBuff before locking cart footprints. Confirm checkpoint IDs, replay inputs and baseline fixture shape with OpenCode before adding convoy benchmark cases. FreeBuff owns asset production and OpenCode owns the benchmark lab.

### FreeBuff — supply cart and cargo assets

- Deliver one usable Roman cart model and reusable cargo visuals for provisions and equipment. The same cart can show loaded, depleted and immobilised states with removable cargo nodes or a simple variant. A distinct broken model, draft team animation, wheel rig, burning effect and new troop animations are optional.
- Use the checkpoint's existing 3D import format, material setup and quality tiers. GLB is the proposed interchange format pending loader confirmation. Provide real dimensions in metres, a ground-level reference pivot, declared forward and up axes, and overall bounds that include any drawbar or draft animal.
- Supply a named attachment point or documented transform for each bundle slot. Provide overall mesh bounds and a proposed simple footprint. The simulation owns the final footprint, visibility, target ID and cart transform. Picking may use the existing proxy or bounding interface. Asset geometry never determines authoritative collision.
- Demonstrate the asset at tactical zoom beside existing troops and verify that the cart and loaded state remain recognisable at all three quality settings. Keep material and geometry budgets aligned with existing O Vau assets. G1.5b can develop with an equivalent placeholder if the final art is still in production.

### OpenCode — tactical simulation benchmark laboratory

- The convoy supplies a headless setup and uses the production simulation entry point. Inputs are checkpoint and ruleset versions, battlefield and route IDs, seed, deployment, tick-stamped commands and an explicit harness tick budget. No browser or asset load is required for the headless runs. The harness budget reports an incomplete fixture as such and does not change the raid outcome.
- Expose canonical state checkpoints and ordered events with tick and sequence, plus the terminal result if reached. Minimum convoy evidence includes cart progress and blockage cause, cargo transitions and exit events, the last actionable tick, and roster and cargo totals. Provide a checkpoint-derived baseline patrol fixture for compatibility.
- Supply three initial convoy workloads to the lab covering unopposed passage, a sustained blockage with escort contact, and a capture-and-withdrawal replay. Ask the lab to report step-time distribution, run-to-run divergence and first divergent tick where applicable. Browser quality-tier checks stay part of playable validation. The lab owns its harness, performance methodology and reports. Set performance budgets after it profiles the checkpoint.

## Implementation plan and estimate

| Work after approval | Exit condition | Engineer-days |
| --- | --- | --- |
| Stage 1. Checkpoint fit and fixtures | Map the actual extension points, record baseline replays and travel time, and confirm three cart slots or bring back the two-cart decision. | 1–2 |
| Stage 2. Headless playable loop | Add cart motion, blocking, local escort decisions, cargo actions, withdrawal and a frozen result in the existing sim. Prove a raid success with a surviving Roman escort. | 3–4 |
| Stage 3. Browser integration | Reuse selection, command and retreat controls. Add cart picking, contextual feedback and the concrete after-action report. Validate with a placeholder or FreeBuff's delivered asset. | 1–2 |
| Stage 4. Deterministic tests and balance pass | Cover the acceptance fixtures, review benchmark evidence when available, and play the six approaches at O Vau's actual scale. | 2–3 |

**G1.5b estimate is 7–11 engineer-days at medium complexity.** This assumes the checkpoint exposes usable movement, occupancy and command integration points. Treat additional movement refactoring as a separate estimate if the checkpoint cannot admit parked cart footprints. The estimate excludes FreeBuff's asset production, OpenCode's bench lab development and deferred improvements.

The main risks are route geometry that makes a stopped cart unreachable, a jam that trivialises multiple pickups, and escort reactions that leave no opening for an outnumbered band. Check approach and exit reachability at each proposed stop, then play and replay raids with different cart positions and response timings. Tune formation spacing, guard presence and interaction duration before considering Stage 2 mechanics.

## Acceptance criteria

- **Correct scale and timing.** The convoy variant runs on 240 × 180 m O Vau with exactly 66 Roman and 35 Lusitanian soldiers in the existing rosters. The validated cart count fits the route. In an unattended fixture, the convoy delivers cargo and the mission remains available for withdrawal. A legal late ambush after five minutes can still achieve the same grade as an early ambush with the same cargo and withdrawal outcome.
- **Viable guerrilla raid.** In playable browser runs, the band can wait for a rear opportunity, target a specific cart, draw a local Roman response, choose capture or destruction, and withdraw via a reachable exit. A raid can reach full success with an active Roman escort still on the field. Exercise all six approaches and demonstrate at least five achieving limited success or better on suitable fixed setups.
- **Believable congestion and recovery.** A halted lead cart makes its immediate followers queue with no footprint overlap or overtaking. The unobstructed lead segment moves on. The stationary cargo is accessible from a legal approach and the escort can contest or recover it. Test that the blocked column never prevents the player's lawful withdrawal. Delay alone earns no raid credit.
- **First-cart exploit check.** On the same seeds and starting deployments, compare immediate immobilisation of the first cart with later-cart raids and attacks on a moving convoy. Repeat at several road positions, including a narrow section. Record bundles denied and secured, losses, orderly withdrawal and how often Roman guards contest or recover cargo. Flag the opening as dominant if it reliably gives equal or better denial and extraction with equal or lower losses across layouts. Treat a repeatable low-risk harvest of the stalled queue or loss of effective escort response as an exploit. Address it with existing guard, placement and timing controls before accepting the balance pass.
- **Cargo and retreat conservation.** Every manifest item occupies one valid state per tick and one terminal state at finish. Test interrupted pickup, duplicate and competing orders, recovery, destruction, deliberate drops, same-tick rout or death at an exit, and both delivery and orderly withdrawal gates. An unextracted load grants nothing. Survivors and deaths reconcile for every group and neither side gains or loses soldiers when the result is read again.
- **End raid safeguards, if included.** The action is unavailable during hostile contact, with accessible cargo or a carried load, or when an active group has no safe exit route. If contact resumes after the order, ordinary combat and crossing rules still apply. Confirm the result waits for actual group exits or the existing loss-of-action condition and credits only cargo already secured by normal withdrawal.
- **Determinism and compatibility.** Replaying the same version, seed, deployment and ordered inputs produces identical authoritative events, ledger and final result. Verify repeated headless runs and browser frame-schedule variations. Existing patrol scenarios retain baseline outcomes and event order, and the checkpoint suite remains green.
- **Configurable balance.** Change an interaction duration and a grade threshold through scenario tuning. Verify the intended tick and grade boundaries move, and replay the previous frozen values to reproduce the previous result.
- **Playable information.** The browser can target a visible cart under each graphics quality setting and with multi-selection. A player can see available exits, distinguish a carried load from supplies brought out and find concrete losses and survivors in the result. No countdown, score display or unsolicited objective notifications appear.

## Later improvements

Defer cart bypass lanes, complex clearance and pull-offs, general traffic management, and pursuit or escort coordination beyond basic local reactions. Bring these back only if O Vau play shows that permanent jams or escort behavior harm the raid. Campaign integration can later validate and atomically apply the frozen result, handle save compatibility and carry forward surviving Roman detachments. A further logistics pass can introduce per-destination stock ledgers, route disruptions and strategic reinforcement and resupply. Captured bundles can add supplies to the band, destroyed bundles can reduce Roman deliveries, and delayed deliveries can matter at the campaign scale once an arrival model exists.

## Approved design decisions

1. **Cart count and layout.** Three carts at forward, centre and rear slots, with the existing 66 Romans and 35 Lusitanians. If clearance fails after footprint and slot adjustments, return for a decision on two carts and re-author the thresholds.
2. **Blockage and escort behavior.** Permanent cart immobilisation and simple local escort reactions. The obstruction creates opportunities through cargo access and is checked for first-cart dominance.
3. **Cargo and risk.** Two bundles per cart, one per carrier group, a provisional 25% carrying speed penalty, and faster destruction than capture.
4. **Timing and presentation.** No global countdown. Use internal grading with configurable playtest thresholds and show concrete after-action results.
