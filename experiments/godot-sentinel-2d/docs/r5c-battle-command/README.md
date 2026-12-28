# R5C — Battle command, formations and scale

Built on R5B (PR #83). **Nobody has played this yet**: everything below was measured or driven by scripts.

![Nineteen warriors, twelve of Penedo's men and six villagers against thirty Romans](01-allies.jpg)

## What was wrong, and what it does now

### "C moves my men instead of attacking"

Reproduced on the unmodified R5B with real key presses in a window:

| In R5B | What happened | Now |
|---|---|---|
| C with the pointer more than 130 px from any Roman | The order became a move. The bands walked to empty ground and stood there | C always attacks: the group at the pointer, or the nearest one that can be reached |
| Right click on a Roman at the edge of his group | Also became a move, because only the middle of the group counted | Any man of the group counts |
| The group under attack falls or runs | All bands stopped | Each band takes the next group it can reach |
| The target stands behind a wall | The band pushed against the wall | It goes round. If there is no way round, the order is refused and the screen says why |

![R5B: C with the pointer on open ground](02-before-c-moves.jpg)

*R5B, before: C pressed with Romans on the field. The order shown is a move.*

### Five orders, one meaning each

| Key | Order | What the men do |
|---|---|---|
| **X** | Move | March to the pointer and hold there. They do not chase Romans they pass, and fight those who stand in the way |
| **C** | Attack | Go for the Romans at the pointer, or the nearest. They go on until no reachable group is left |
| **V** | Hold | Stop, close ranks and keep this ground. Also gathers scattered men |
| **Z** | Follow | Stay with Viriato and fight beside him |
| **R** | Retreat | Break off and leave the field. The only order that leaves it |

- **Choosing:** 1–5 a band, `` ` `` all, **6** everyone who fights hand to hand, **7** everyone who shoots. Shift adds a band.
- **Bands by weapon:** a new campaign sorts the men into swords, spears and slings. The player can still move anyone.
- **Every order has a button**, and the band cards show the formation and what each band is doing.
- **An impossible order is refused in words**, and the men keep the order they had.

![Attack, with the target marked](03-attack.jpg)

### Three formations, three uses

![Line, Compact and Loose](04-formations.jpg)

| Tab | Front of 12 men | Good for |
|---|---|---|
| **Line** | Widest | Holding: shields cover each other |
| **Compact** | Under 52 px, a four-tile gate | Breaking through, gates and streets |
| **Loose** | Men a third further apart | Under javelins and slings: least hurt in the test |

Romans keep their line and rotate; the Lusitanians break formation more easily and move faster.

### Palisade and straw ball

![The palisade in hand, turned](05-palisade.jpg)

- **The palisade turns before it is set down:** Q and E, or two buttons, 15 degrees at a time. It can still be turned where it stands.
- **It bars what it shows.** The tiles it closes are the ones drawn. Men and Romans walk round it. It cannot close the only way through.
- **"Palisade" is the one word used**, "Paliçada" in Portuguese. "Stockade" and "stakes" are gone from the screen.

![The straw ball: refused](06-ball-refused.jpg)

- **The straw ball shows its whole path** before it is placed. Green means it works. Red comes with the reason.
- **On level ground it can now be used too**, pushed a short way by hand. In R5B it could not be placed anywhere on open and most woodland fields.
- Nothing is spent until the click. Escape or a right click puts it away.

## Larger battles

| Encounter in the valley campaign | R5B | R5C |
|---|---|---|
| Company at the start | 13 | 19 |
| Patrol | 21 | 31 |
| Village raided for tribute | about 29–35 | about 43–49 |
| Village to be burnt | about 37–43 | about 49–55, **67 and more with allies** |
| Vetilius's column | 41 | 55, **about 80 with allies** |
| Castra Alta, full | 43 | 64, 76 with the warband |

**Where the men come from.** No soldier appears from nowhere:

- **The valley grew by half on both sides:** warriors, garrisons, columns and the young men each village can spare. A ration feeds half as many more, so hunger bites at the same moment as before.
- **Sworn villages send men** when a larger Roman force is near them, up to 12 and never more than 40 % of their young men.
- **Penedo's warband can march with the company** (a new choice when Penedo is sworn). It eats from the company's food.
- **Any village warned in time defends itself**, not only friendly ones.
- **The dead are gone:** from the company, the village or the warband they came from.

So the way to a large battle in a normal campaign is to win allies. The older, larger world keeps its old numbers.

## When Viriato falls

![Viriato is down](07-viriato-down.jpg)

| | Before | Now |
|---|---|---|
| He falls, his men win the field | Dead, and the campaign went on without him | Found alive at 5 health. He cannot fight and mends slowly. Another leads |
| He falls, the field is lost or left | Dead, and the campaign went on | **He is dead and the campaign ends**, with its own ending |
| Caught on the map, unable to stand, nobody left | The company vanished | Taken by Rome: its own ending |

![The report: found among the fallen](11-found-alive.jpg)

![The end](08-the-end.jpg)

The same rule holds in the field, a village, the fort and the praetor's camp. In a night raid, falling inside the camp ends the raid, and with it the war. Other warriors struck down on a field we hold are found alive 45 % of the time.

## The campaign as a whole

`tools/sim_war.gd`: twelve ways of playing, six campaigns each, played by scripts.

| 72 campaigns | R5B | R5C |
|---|---|---|
| Victory (Vetilius starved out, beaten or held off) | 18 | 21 |
| A divided valley | 30 | 23 |
| Defeat | 24 | 28 |
| Doing nothing | 6 of 6 submit | 6 of 6 submit |
| Attacking everything in sight | 6 of 6 lost | 6 of 6 lost, all with Viriato taken |
| Raids and ambushes only | 3 victories of 6 | none: 3 divided, 3 submit |

The balance of the whole holds. **The one that got worse is living by ambush alone.** The scripts use neither allies nor palisades, so a player has more to work with.

## Performance

`tools/perf_battle.gd`, in a window, 1600 × 900, GTX 1060 6 GB, vertical sync off, nothing else running. R5B and R5C on the same machine and seed.

| People | Open ground, frames/s | Slowest 5 % of frames | Woodland, frames/s | Slowest 5 % |
|---|---|---|---|---|
| 25 | 186 → 167 | 6.5 → 7.0 ms | 136 → 135 | 10.0 → 10.1 ms |
| 50 | 128 → 118 | 11.0 → 10.7 | 105 → 102 | 13.0 → 13.4 |
| 75 | 90 → **99** | 17.3 → 12.0 | 81 → 74 | 18.0 → 18.3 |
| 100 | 71 → **76** | 23.5 → 16.0 | 67 → 65 | 23.3 → 18.2 |
| 120 | 58 → **65** | 30.0 → 19.1 | 54 → **59** | 31.4 → 20.7 |
| 150 | 47 → **53** | 38.8 → 23.7 | 45 → **49** | 38.4 → 24.7 |

| Village: people | Frames/s | Camp: people | Frames/s |
|---|---|---|---|
| 49 | 89 → 101 | 49 / 55 | 101 → 116 |
| 63 / 61 | 75 → 80 | 63 / 69 | 97 → 98 |
| 118 / 130 | 41 → **51** | 118 / 124 | 41 → **63** |

- **The average gain is small; the stutter is what went.** The worst frames at 120 people fell by a third.
- **How:** the men think in three groups on alternate steps instead of all at once. Movement and blows still run 60 times a second. A man may react up to a tenth of a second later.
- **Below 75 people it is slightly slower** on open ground, still above 110 frames a second.
- **At 120 in woodland it is just under 60**, and at 150 below it. The simulation takes 9 of the 17 ms; the rest is drawing.
![A hundred and twenty people in woodland](10-stress-120.jpg)

- Making a field takes 95 to 240 ms and opening the battle 210 to 470 ms, as before.

## Is it easier to command? An honest reading

- **Yes, for giving orders.** The reproduced faults are gone, and each order can be seen on the ground, on the card and in words.
- **Partly, for reading the fight.** With 50 or more in hand-to-hand, it is still a knot of men. Red marks under every Roman, bars under the chosen band and smaller figures help. They do not solve it.
- **Only a person can say** whether it feels clear.

## Difficulty, and how much is Viriato

`tools/measure_viriato.gd`: the starting company in open country against one Roman group, no preparation, no village.

**Orders only.** Nobody plays Viriato; the bands attack whenever they stand idle. 32 battles a line:

| | Romans | Won | Viriato down | His kills |
|---|---|---|---|---|
| R5B, 13 of ours | 16 | 81 % | 19 % | 1.2 |
| R5C engine with R5B's numbers | 16 | 75 % | 28 % | 1.2 |
| R5C, 19 of ours | 20 | 78 % | 22 % | 1.1 |
| R5C, 19 of ours | 22 | 78 % | 22 % | 1.0 |
| R5C, 19 of ours | 24 | **44 %** | 56 % | 1.0 |

- The new engine is not harder. With larger numbers, though, the same proportion is: Viriato is one man among nineteen, not thirteen.
- So a starting company should not meet 24 Romans in the open and only give orders. The campaign's patrols are 12. A larger column calls for a village, allies, a palisade or an ambush.

**With Viriato played by scripted hands**, 24 Romans in R5C and 16 in R5B, six battles a line:

| | Won | Viriato's share of the kills | Companions dead |
|---|---|---|---|
| Never stops clicking, starting company | 100 % → 100 % | 75 % → **64 %** | 0.2 → 0.3 |
| The same, unarmed recruits | 50 % → 33 % | 66 % → 65 % | 4.5 → 2.8 |
| The same, veterans in mail | 100 % → 100 % | 62 % → **47 %** | 0.0 → 0.0 |
| Fights beside his men | 100 % → 100 % | 57 % → 57 % | 0.7 → 0.8 |
| Orders only, veterans in mail | 100 % → 100 % | 6 % → 2 % | 0.3 → 1.5 |

- His share fell because there are more men, not because he was made weaker.
- **With fast hands he still does more than half of the killing** beside a starting company. That is a script that never tires of clicking.
- With unarmed recruits he cannot carry the battle: he falls in most of them.

In a village and at the fort, orders only, three to six battles each:

| | Starting company | Armed and seasoned company |
|---|---|---|
| Tribute, 24 Romans | 3 of 3, 6 dead | 3 of 3, 1 dead |
| Punishment, 28 to 36 Romans | 28: 6 of 6. 32: 1 of 6. 36: none | 36: 3 of 3, 5 dead |
| Castra Alta, storming | 2 of 3, 7 dead | 3 of 3, 2 dead |
| Castra Alta, burning the stores | 1 of 3 | 2 of 3, and 1 orderly withdrawal |

![Inside Castra Alta](09-fort.jpg)

## Tests

**All 49 suites pass** (28 December 2026). `run_tests` has a timing test that fails when six suites run at once; alone it passes, 96 of 96.

New: `test_battle_command` (orders, groups, formations, crowding, palisade, ball, screen, words) and `test_battle_scale` (allies, sizes, Viriato in every kind of battle, endings, saves).

Old tests changed, and why:

| Test | Change | What it still checks |
|---|---|---|
| `test_campaign_missions` | Another seed: with orders obeyed, the old one lost nobody | Dead, wounded and experience stay with each man |
| `test_war` | The warband's size is read from the rules; "taken" and "lost" are now two endings; the old save steps aside from a raid that now crosses its way | The same |
| `test_combat_polish`, `test_equites` | The keys for attack and retreat; a target is found within the first tenth of a second | The same |

The GitHub checks do not run the Godot suites.

## Controls

In the game: **?**

```
WASD   Walk        Shift  Run         Ctrl  Dodge
Left click  Strike      Right click  Shield
Q / F / E   Change weapon / Throw a javelin / Use
H           War horn

1-5  `  6  7   A band / All / Melee / Ranged
Z X C V R      Follow / Move / Attack / Hold / Retreat
Tab            Line, Compact, Loose
G / N          Lie in ambush / Send the villagers away
Space          Pause. Right click gives orders while paused

Before the battle
P / B          Palisade / Straw ball
Q / E          Turn the palisade
Left click     Set it down     Right click, Esc  Put it away
```

## Try it

In `experiments/godot-sentinel-2d`, with Godot 4.7.2:

```powershell
$godot = "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe"
& $godot --path . res://scenes/micro.tscn
& $godot --headless --path . --script res://tools/test_battle_command.gd
& $godot --headless --path . --script res://tools/test_battle_scale.gd
& $godot --path . --script res://tools/perf_battle.gd -- --window --ground=open
```

## Decided without asking

- **C is attack, V is hold, R is retreat, X is move.** In R5B V was retreat.
- **The whole valley grew by the same proportion**, instead of only the Romans.
- **A punitive column brings 30 men.** With 36 the starting company lost every time; with 30 it wins about half, as in R5B.
- **When no Roman is left standing, the wagon is ours.** It used to roll off a field already won.
- **Figures are drawn at 85 %.** It changes nothing in the fight.
- **Viriato's fall ends the campaign only if the field is lost.** This is the rule to judge in a playtest.

## Known limits

- The hand-to-hand knot, described above.
- Allies have no names: they are counted, not followed one by one.
- The camp is still one design, and each village has two ways in.
- Prepared palisades and balls are not saved, because a battle cannot be saved half way.
- After 420 seconds in the camp the company still withdraws by itself.
- 150 people in woodland run at 49 frames a second. The campaign does not reach that number.
