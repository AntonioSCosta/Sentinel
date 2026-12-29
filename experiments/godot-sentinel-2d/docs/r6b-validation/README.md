# R6B: final validation

Code validated: `370a8280343b200fbfa2e33cb0e6cb2bfe5d9dca`, from a clean export. Later commits on this branch change documents only.
Everything here is automated. It is not a human playtest.

## Result

| | |
| --- | --- |
| Godot suites | 57 run. 56 pass together; the other, `run_tests.gd`, passes 96 of 96 alone, twice |
| Scripted routes, campaign and battle, most of them in a real window | 36 run, no failures |
| GitHub CI | covers the web game only: **none of these suites run there** |

The one failure is a speed test: a campaign step must take under 2 ms. It took 2.26 to 2.86 ms with six suites sharing the computer and the owner's game
open. Alone it passes. The limit was not changed.

The full set was run three times: on `90bf7f8`, after the first corrections, and again on the final code after a last correction to the map.

## Commands

From `experiments/godot-sentinel-2d`, with `$godot` as the Godot 4.7.2 console program:

```powershell
& $godot --headless --path . --script res://tests/campaign/run_tests.gd
```

```powershell
Get-ChildItem tools/test_*.gd, tools/quality/test_*.gd | ForEach-Object { & $godot --headless --path . --script $_.FullName }
```

Routes: `journey_v07.gd -- --seed=49` and `--route=pass` (headless, `--fixed-fps 30`), `e2e_flow.gd`, `e2e_hybrid.gd`,
`e2e_campaign_raid.gd` (headless), `play_camp_raid.gd -- --plan=quiet|arms|loud` (`--fixed-fps 60`), and every `--only=` of `capture_trade`,
`capture_refinement`, `capture_living_world`, `capture_campaign`, `capture_places`, `capture_deployment_campaign` and
`capture_command` except its `stress` measurement.

## Defects found and corrected

| Defect | Effect | Correction | Proof |
| --- | --- | --- | --- |
| Materials of a work in hand weighed nothing | Beginning a palisade made room to buy more; cancelling gave the timber back, over the carrying limit | `company.gd › carried` counts them, and what is being cut | 4 of 4 checks in `test_integrity.gd` failed before |
| A band sneaking past a sentry attacked him | The alarm went up when the player had ordered only a move. Since R5C | One line in `hybrid_sim.gd › _in_the_way`: while sneaking, strike only at someone who has turned on us, as already happened when standing still | `test_camp_raid.gd` failed before |
| Merchants were drawn as a Roman standard and a swordsman | They looked like soldiers | Existing civilians and an ox with baskets | [picture](merchant-before-after.png) |
| The news box covered 6 px of the order bar on the map | The first word of the bar was cut, in English and Portuguese. Since R6A added *Hunt* | `hud.gd`: news slightly narrower, bar kept clear of it | the `navigation` route failed at all four resolutions in both languages, and now passes |
| Battle help lost its Portuguese on some Windows checkouts | With `core.autocrlf`, a text of several lines gained CR and no longer matched its translation | `.gitattributes`: scripts keep LF. Copies already checked out with CRLF change only when the file is next updated | `test_battle_command.gd` failed on an export with CRLF |

No rule, price or balance figure was changed. Deployment was not touched.

## The broken routes

Running every scripted route, and not only the usual ones, showed more than the two that were known. All are repaired; none was removed
or disabled, and no check was weakened. The game itself was right in each case, except where the table above says otherwise.

**`journey_v07.gd`, both routes.** Outdated assumptions, already failing on 21 December, long before R6:

- it expected no Romans on the way, but since V0.2A a patrol walks the road by the Vau. It now withdraws from those it meets;
- the pass was given in coordinates of the smaller map that R2-H replaced;
- since R5E a battle waits while the company forms up. The script now begins it with Space;
- since R6A.1 a won field stays open until the player ends it. The script now presses Enter;
- since R5D the clock stops when something is sighted. The script now lets it run again;
- a click on a convoy now opens its panel, so the script uses *Follow*.

Three check names changed with this: "ends by itself" became "is fought to its end".

**`e2e_campaign_raid.gd` and `play_camp_raid.gd`.** Failing since R5C (`b3bed23`). The new formations bring the band 35 px from the ditch
patrol instead of 41, close enough to be seen if it leaves at once. That is intended, so the script now waits for the patrol to pass.
`play_camp_raid.gd` with the plan `arms` still failed, and that led to the sneaking defect above. It must be run with `--fixed-fps 60`: with frames of
uneven length the patrols are not met at the same moment each time.

**`capture_command.gd`, palisade and straw ball.** Failing since R5E: only what the company carries can be set down, and only while it forms up. The
script now carries one of each and gets that phase.

**`capture_places.gd`, `fort_left`.** It exists to show the company leaving a Roman camp, but its bands now beat the garrison first. They leave after 40
seconds. That fifteen men can do this to thirty was seen in **one scripted fight**, in which the script played Viriato. It says nothing about balance, but is
worth watching in a playtest.

## Economy

`tools/test_integrity.gd` (new, 48 checks) counts all silver, food, materials, arms and works in the world, before and after:

- 6000 random orders with 284 deals over several seeds, saved and loaded every ten orders;
- eight days in six seeds with merchants, villages, bandits and work going on;
- starting and cancelling works at the carrying limit;
- robbery of a merchant, and recovery by beating the bandits.

Nothing appears, is duplicated or is lost in a deal. A refused order changes nothing. What a warrior wears is never offered. Loading a save gives
the same world. The carrying limit was the only defect.

Goods do leave the world in these cases. They are losses, not exploits, and were left alone:

- what bandits stole is gone if they disperse from hunger, join Viriato, or are beaten without our holding the field;
- soldiers who strip a merchant of food do not add it to any store.

Loot, game and a drop in the number of men can still take the company above its limit. It then marches slower, by design.

## After the battle

`test_aftermath.gd` covers every kind of battle: reasons for victory and defeat, pursuit, men in flight, the fallen, Viriato wounded, a result
applied once. `test_integrity.gd --part=skies` fights the same battle by day, at night, in rain and in rain at night, to the end and back to
the campaign: the fallen, loot and experience match exactly and are never applied twice. Night and rain are unchanged.

## Performance

GTX 1060, 1600×900, vsync off. **The owner's game was open**, so both versions were measured again on the same day, one after the other. The first
column is what the R6B page gives, taken alone on the computer.

| | R6B page | before the corrections | final code |
| --- | --- | --- | --- |
| step, waiting / marching | 0.75–0.79 / 0.82–0.87 ms | 0.81–0.83 / 0.85–0.90 ms | 0.84–0.85 / 0.90 ms |
| save / load | 5.2–6.3 / 8.7–10.9 ms | 5.6–6.2 / 9.2–9.9 ms | 5.7–6.5 / 10.1–10.3 ms |
| map, paused / marching | 262 / 174 fps | 211–221 / 138–148 fps | 230–231 / 144–145 fps |
| battle, 25 / 50 / 75 people | 162 / 112 / 95 fps | 156 / 102 / 86 fps | 150 / 101 / 85 fps |
| battle, 100 / 120 / 150 people | 76 / 65 / 52 fps | 68 / 59 / 49 fps | 68 / 58 / 49 fps |

Before and after are within the noise. The drop against the first column appears in both, so it comes from the open game, not from the code.

New measurements: with both merchants on the road a step costs 0.02 to 0.26 ms more than with no market. Opening the trade window takes 19–20 ms, and so does
each press of + or − (28 ms at worst), because the window is drawn again in full. That is about one frame: not noticeable, but it would grow with more goods.

## Known limits

- Balance was not measured again, because no rule changed. The captains' figures in the R6B page are from before the carrying
  limit was corrected; those captains build almost nothing.
- Raids play differently when a hidden band passes a sentry: it no longer attacks. That is a change the player can feel.
- Deployment remains unsatisfying for the owner: [backlog](../backlog-battle-deployment.md).
- Building palisades and straw balls has not been tried by a person.

## Decisions taken without asking

- The merchant uses existing civilian figures until R6C has its own.
- The sneaking band was corrected here although it dates from R5C, because it is a plain defect.
- The map's news box is 15 px narrower.
- PR #88 was left as it was: all corrections are on the R6B branch.

## Recommendation

R6B is ready to merge after #88, once the owner agrees. Nothing known blocks it. Suggested order: #88 into `develop`, then #89. Before R6C, try
one palisade and one hidden raid by hand.

See also: [handoff for R6C](../r6c-handoff.md).
