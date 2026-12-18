# V0.7 — Persistent bands and training

This checkpoint makes the existing three campaign groups meaningful without adding a separate XP tree or changing free-play balance.

## Organize the company

The company panel shows the same three persistent tactical identities: **1 Wolves, 2 Bears, 3 Lynx**. Their labels and hotkeys remain stable when another band has no fit warriors. Regroup in the company panel before initiating contact. Group changes are locked while a request is frozen. Personal XP and equipment are unchanged by reassignment; teamwork must be relearned in the new band.

The displayed profile uses the fit members who will actually deploy, excluding the acting leader (Viriato or the existing replacement). A specialty requires at least two members and at least 60% of the deployed band in one role: sword infantry = Raiders; spears/scouts = Spear Wall; slingers = Slingers. Otherwise the band is Mixed.

## Earn training

Each non-leader warrior has an optional group-service mark, initially 0 (including older saves). A qualifying real Hybrid battle must contain at least three accumulated seconds of shared combat exposure: an enemy nearby or active attack/throw, a steady squadmate within 64 px, and no retreat order. At least two qualifying survivors from the same frozen group must return. Each earns one mark, capped at four, through the existing once-only campaign result. Idle units, isolated individuals and the dead do not earn it. Losing or reassigning members changes the collective profile; wounded and otherwise unfit warriors are not deployed artificially.

Average marks among fit field members grant **Drilled** at 2.0 and **Seasoned** at 3.2, with at least two members. In battle the current effective tier may fall as warriors are lost, flee or extract, but cannot rise above the starting tier. The campaign roster and the battle squad tooltip display the profile, and the result ribbon shows warriors who trained together.

## Tactical benefits (provisional)

All benefits require local squad support, rather than a global aura. There is no new direct damage multiplier.

| Benefit | Drilled | Seasoned |
|---|---:|---:|
| Cohesion bonus, while supported and not running/retreating | +0.04 | +0.08 |
| Spear wall, defending in LINE, frontal only | +2.5 pp block chance | +5 pp |
| Raiders, attacking in WEDGE, sword windup stamina | −5% | −10% |
| Slingers, throwing from elevated terrain, not running | −6% | −12% |
| Horn morale bonus, supported nearby member | +2 | +4 |

The existing caps, fatigue, ranks and morale still apply; a mixed band benefits from cohesion and horn support but not a specialty. The campaign morale score now maps to an initial 75–100 combat morale (bounded to avoid automatic routs). Quiet passive recovery has a ceiling six points over deployment morale, fourteen near the commander, and does not drain deliberate horn/rally gains. The existing campaign morale result rules are unchanged.

## Playtest

1. Open a campaign and use its company roster. Keep cohesive groups with a majority weapon type; do not endlessly move individual warriors between bands.
2. Fight using the Hybrid provider. Check the named squads/keys and hover over the cards for active training and specialty conditions. Choose LINE and Hold for spears, WEDGE and Attack for sword infantry, high ground for sling fire. Use H for the horn.
3. Return to the campaign and inspect the result ribbon, roster and each band's bond value. Repeat with survivors and compare a newly drilled band. Wounded warriors remain unavailable until fit.
4. Save/reload, rearrange one soldier, and confirm the personal rank stays while the new band loses that individual's accumulated service.
5. The standalone scenarios and legacy provider do not award collective training. The legacy provider's combat remains unchanged.

## Verification and scope

`tools/test_squad_progression.gd` covers old saves, named and sparse groups, composition, actual stamina costs, spear conditions, cohesion, morale and horn recovery, qualification limits, duplicate receipts, and carrying the unlocked tier into the next request. `tools/test_campaign_missions.gd` uses real campaign data and order-driven combat to check earned group training and persistence. All preceding V0.6 regression suites remain part of the checkpoint. Controlled boundary fixtures advance simulated exposure deliberately; they are not claims of human balance validation.

No new save format, custom band naming, active skill tree, new troop art, physical supply carrying or persistent cavalry were added. Human playtesting is needed to tune the bonuses and progression rate.
