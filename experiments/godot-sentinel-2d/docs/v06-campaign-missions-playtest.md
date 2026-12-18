# V0.6 — Campaign mission consequences

This checkpoint extends the **existing** Hybrid campaign bridge. It does not replace the regional campaign, its roster, the canonical request/result v1 contract, or the version-4 save format. The original tactical provider remains available as the legacy fallback; standalone Hybrid Combat still offers all five V0.5 scenarios.

## Which battles change?

- Loaded convoy or tribute column at O Vau: Supply Raid. Seize the cart and then withdraw the leader plus enough steady companions to make five orderly withdrawals total (or all initially fit warriors for a smaller company). Four-minute battle limit. Only successful extraction awards the frozen request's food, silver and equipment. An early withdrawal saves lives but earns no extraction credit; panicked fugitives also earn none. Mode A can capture the cart even with a lone replacement leader. Mode B returns to squad command when the leader extracts.
- Roman-initiated meeting in Mountain Pass: Hold the Neck. Hold the marked area with five steady warriors (or the smaller initial roster) for forty cumulative uncontested seconds, within four minutes. Small attacking patrols fill the nearest authored Roman positions first, so they actually contest the neck. A victory sends the defeated party away using the existing campaign consequences.
- All other contacts, including player-prepared mountain ambushes and village defenses, retain their prior win conditions. No mounted troops are added to the persistent Roman roster in this checkpoint.

## What persists?

The canonical result is applied once: living warriors keep health and XP, fallen warriors appear by name in the memorial, wounded warriors sit out until recovered, Roman groups conserve their headcount, and recovered cargo is removed from the Roman party and added to company inventory. An additive mission entry on the encounter receipt records progress, completion, wounded and total XP; the campaign contact card and result ribbon expose the objective and aftermath. Existing saves require no schema change and a pending contact is resolved from its frozen request.

This is an abstract extraction contract, **not** physical cargo carrying. Living warriors still regroup with the company under the existing campaign survivor rule, even if they had not individually reached the exit when the battle ends. There is no new captive or missing-in-action system. The objective, allocation rules and four-minute limits need human balance feedback.

## Playtest

1. Open the campaign (Two Crossings or the full region), find a loaded Roman convoy and choose **Fight** (Hybrid). Do not choose the legacy engine if testing these objectives.
2. In Mode A, order the company near the cart. In Mode B, approach when its escort is broken and interact with E. Once taken, order the squads to withdraw (V/R); move the leader to the withdrawal point and interact in Mode B, or order the leader to withdraw in Mode A.
3. Return to the campaign and inspect supplies, equipment and the company roster. Save/reload, then enter another contact. Fallen and sufficiently wounded warriors must not appear in the new request.
4. Try withdrawing before capture: you should not receive any supplies. A failed raid in Two Crossings retains the existing retreat provisions cost.
5. On the full regional map, let a Roman party initiate an open-field contact in hills/mountain terrain mapped to Mountain Pass. Defend the marked neck; the timer pauses while Roman warriors are contesting it. Compare with a prepared ambush on the same terrain.

## Automated acceptance

Run `godot --headless --path . --script tools/test_campaign_missions.gd` from the Godot project. The test uses the real campaign JSON, frozen requests, actual HybridMain signals, the campaign HUD, campaign application, actual disk save/reload and two complete order-driven battles (deterministic full region seed 147). Controlled edge cases test retreat, late capture, panic, a lone replacement leader, duplicate receipts and Two Crossings retreat costs. The nine V0.5D regression scripts remain part of the checkpoint.
