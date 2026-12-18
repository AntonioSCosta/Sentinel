# SENTINEL V0.5B — Ambush discipline checkpoint

## Player behavior

- Select one or more Lusitanian squads (1–5, Shift for additive selection).
- Press G or the **G Ambush** order button to stop the selected squads in their current formation.
- Held squads do not pursue enemies or release missiles, even when a target enters slinger range. They still defend against an enemy within their normal melee reach. No automatic concealment or damage bonus is granted; existing terrain concealment rules apply.
- Explicit Move/Hold can reposition a waiting squad. A valid Attack, Follow or Retreat order overrides the stance. G releases it without issuing an attack.
- Viriato himself is never included in the stance. Both control modes and tactical pause support the order. The selected-squad button changes to G Release; squad cards show a diamond and a tooltip explains the stance.
- One preparation slot (stakes or burning straw) is unchanged. The rockfall remains retired.

## Balance checkpoint

The preceding commit reduces Viriato's direct javelin base damage from 34 to 24 (high ground: 40 to 29), travel speed from 425 to 350 px/s (high ground: 470 to 390 px/s), recovery from 1.05 to 1.30 seconds, and raw stamina cost from 12 to 15. Fatigue reduces damage further. First-contact resolution is restricted to direct Viriato missiles to preserve the established AI combat pacing.

## Acceptance playtest (Godot 4)

1. O Vau, Mode B: select Slingers during preparation; press G, start battle, wait for the Roman column to enter range. Verify the slingers neither move toward the column nor fire prematurely.
2. Select Blades or Spears and repeat. Reposition with X/Right-click. Check the indicator stays active; a nearby attacker can still be met with a close strike.
3. At the desired moment, press C on an enemy formation. Check the selected squads release the stance and engage, without affecting unselected squads.
4. Repeat in Mountain Pass and Mode A, explore G toggle, Follow and Retreat. Confirm no ambiguous queued direct-control actions when switching modes.
5. Check Viriato's new javelins against frontal shields and from high ground. Report perceived damage, range, battle pacing and whether synchronized ambushes create a meaningful tactical choice.

## Regression commands

From the experiment directory, run Godot with `--headless --path . --script` and the following scripts:

- `tools/test_ambush_hold.gd`
- `tools/test_guerrilla_actions.gd`
- `tools/test_trap_presentation.gd`
- `tools/test_hybrid_combat.gd`
- `tools/test_squad_order_regression.gd`
- `tools/test_campaign_march_presentation.gd`

## Scope for the next checkpoint

Do not change existing army composition, damage pacing, arena terrain or trap presentation until the above manual playtest is accepted. Next candidate: a Roman flank pressure prototype (Equites), with its own counterplay and a separately validated silhouette/locomotion pass. The existing stakes are a passive slowdown, not an instant anti-cavalry kill zone.
