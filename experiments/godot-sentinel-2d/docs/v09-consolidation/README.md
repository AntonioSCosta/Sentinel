# V0.9 consolidation

An independent review of PRs #73 and #74 at `daaec19` (V0.9b) raised seven findings. This round checked each one
against the latest working build, V0.9d (`4e8b54d`, PR #75). Fixes are local to the existing systems: Rome
(`scripts/campaign/sim/rome.gd`), the encounter contract (`scripts/campaign/sim/encounters.gd`) and the raid overlay
(`scripts/hybrid/raid_watch.gd`, `hybrid_hud.gd`). No new system was added.

The regression test is `tools/test_consolidation.gd`. On V0.9d (`4e8b54d`), 27 of
its 45 checks fail. With the fixes, all 45 pass. Every other suite gives the same result as on V0.9d when run in
sequence. `test_micro` fails on both.

| # | Finding (review at daaec19) | Severity | At V0.9d | Fix |
|---|---|---|---|---|
| 1 | Captives derived from punished villages each time: the same men could be freed again | P1 | Confirmed | Rome keeps a record, `state.rome.captives` (`{village: n}`). A punitive raid that ends adds to it; evacuated men leave it. Older saves are filled from the old rule once. |
| 2 | Smithy arms were a fixed list: every raid on the same camp could take them again; loot checked by count only | P1 | Confirmed | The column carries a persistent stock, `p.arms`, sent in the request as `sides[1].arms`. Recovered arms leave it, and only a refit at its fort restores it (`raid.armoury`). Loot must match `equipment_recovered` kind by kind and stay within the stock. |
| 3 | Provisions destroyed had no upper bound | P1 | Already fixed in V0.9d | No change. `supply.stores` is a share of the column's real food, `raid_counts` refuses more than that, and `Rome.supplies_burnt` deducts once. Covered by three raids with a save and load between them. |
| 4 | Raid results only partly validated | P1 | Confirmed (prisoner counts, outcome, withdrawal, priority, losses and types unchecked) | Every field the campaign reads is checked before anything is applied (see `contracts/encounter_request.v1.md`). A refused result leaves the save byte-identical (14 malformed cases tested). |
| 5 | Priority could be switched onto a goal already met, turning a partial raid into a complete one | P2 | Confirmed | `set_priority` refuses a goal that is already met. Switching to an unfinished goal is still allowed, and `priority_initial` is kept. |
| 6 | The end screen and the result showed objectives the raiders never found | P2 | Confirmed on the end screen ("captives out 0/2" for an unseen pen) | The end screen names only the objectives found. The result keeps everything for the campaign. |
| 7 | Rome reading what it should not know | P2 | Not reproduced | Rome only reads its own state and `rome.last_sighting`; it never reads the company's position. The player sees supplies only through `Rome.supply_read`, which gives no numbers. |

The consolidation found one more defect: the campaign result strip read a raid as a "Neck held 0/0" mission. It now
shows the raid's graded outcome (`ui.res.camp_raid.*`, in en and pt-PT).

## PR #76 follow-up: stricter result validation and the armoury refit

`tools/test_raid_validation.gd` (40 checks; 20 failed on the previous commit, 0 now).

**Confirmed and fixed** in `Encounters._validate_raid`: fractional quantities were truncated and accepted (2.5 rations
burnt, 1.5 captives freed, 0.5 casualties); a `null` or text quantity crashed the validator (`int(null)`) or was coerced
(`"1"`); `outcome` was never compared with the objective rows, so a partial raid could be reported complete (or the
reverse), and `defeat` could pair with an orderly withdrawal or a field victory; `roman_dead` was not compared with the
Roman groups' dead; a lost field could leave warriors standing; the totals were not compared with the rows. All are now
refused before any change (`raid_shape`, `raid_outcome`, `raid_losses`, `raid_rows`). Real RaidWatch results pass
(`e2e_campaign_raid`, `test_raid_objectives`); earlier bare-row results are exempt from the row checks.

**Armoury refit: a deliberate abstraction, not a conservation bug.** Rome has no equipment economy yet, so the
column's armoury (`raid.armoury`) is restored in full when the column is resupplied at its own fort (arrival home,
sortie start, resting there). It never refits in the field (tested: six days out, the stock stays at 3), and only for a
column that has lost arms. What the company carries off stays taken. A real Roman equipment economy (fort stock, cost,
delivery by convoy) is left for a later version. The code comment, rules `about` and this note state it.

## Branch ancestry

`main`, `experiment/sentinel-v05b-guerrilla-warfare`, `feat/v09a-raid-infiltration`, `feat/v09b-raid-objectives` and
`feat/v09d-roman-logistics` are all ancestors of this branch, so none of their work is missing.

`experiment/sentinel-v05c-tactical-depth` (`0d16245`) is **not** an ancestor. Its two commits, signal-coordinated
ambush and squad reserves, are absent from the current build.

### Plan to integrate V0.5c (separate task; not done here)

1. **Resolve the key conflict.** The current build binds G to ambush and T to stealth. V0.5c binds T to ambush, G to
   signal and Y to reserve. A plain merge keeps both handlers, and the later V0.5c lines never fire. Proposal: keep
   G for ambush and T for stealth, and give signal and reserve free keys after checking the help overlay.
2. **Resolve the conflict in `hybrid_hud.gd`.** Bottom dock buttons and the ambush-mode indicator.
3. **Merge or cherry-pick** `e40e1d6` and `0d16245` in a branch from this one, then run `tools/test_tactical_depth.gd`
   (the V0.5c test) and the whole battery.
4. **Check the interaction with the raid overlay.** In a raid, T is stealth, so a "held until signal" order should not
   wake the camp.
