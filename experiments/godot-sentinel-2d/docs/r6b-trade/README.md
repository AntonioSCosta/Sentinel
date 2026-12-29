# R6B — Trade and military construction

Built on R6A.1. One store of goods, one silver, one clock and one save file: nothing here has an inventory or a currency of its
own. Automated runs and captures below are not human playtests. Later checks and corrections: [final validation](../r6b-validation/README.md).

## What the player can do

1. **Trade.** Every village has a market, opened from its card. Two merchants, Boutius and Reburrus, travel the valley with
   their own goods and silver; met on the road or in a village, they trade too. All goods go on one table with − and + (1 or 5 at a
   time), the window shows at once what is paid, received and left, the load, the days of food and the pace, and **Agree**
   does it all together.
2. **Get materials.** Timber and straw: bought, cut by the men themselves, or taken from captured carts (timber).
3. **Build.** Stores → *For the next battle*: one to three palisades or straw balls in one press.
4. **Carry, set down, fight, recover or lose them**, as before, from the same stock.

## The rules

**Where goods come from** (`trade.gd`, `micro.json › market`)

| Village | Makes, up to | Will also buy |
| --- | --- | --- |
| Ribeira | 20 straw, 6 timber, 2 slings; food is cheapest here | spears |
| Vau | 14 timber, 2 falcatas, 3 spears, 2 caetras | straw |
| Penedo | 12 timber, 3 hide coats, 3 javelins, 1 caetra | falcatas, straw |

- Goods return one at a time, on a fixed number of days each. A raid takes 30–70 % of goods and silver. Punished, burnt or
  hungry villages make nothing. Opening the window creates nothing.
- Villages and merchants pay with silver they have. They stop buying arms beyond what they have a use for.
- A price depends on the good, on who is selling, on how they feel about us, and on whether they have little, enough or plenty.
  It does not move with time. Villages that work for Rome refuse.
- What a warrior carries is never offered. The company cannot buy more than it can lift; above its capacity it marches slower.

**Merchants** enter by the western road, visit the three villages, sell and buy there, and leave with what they earned. They
return days later with the same limited stock. They take no road that passes near bandits or soldiers on a raid, and when either
comes close they run for the nearest houses. Bandits take everything; beating those bandits gives it to us. Soldiers collecting grain take their food. No random
numbers are used.

**Works** (`works.gd`, `world_rules.json › materials, works`)

| | Needs | Time | Crew | Weighs |
| --- | --- | --- | --- | --- |
| Palisade | 8 timber | 4 h | 5 | 8 |
| Straw ball | 8 straw | 2 h | 3 | 4 |
| Cut timber, in woods | — | 4 h | everybody, 1 for 2 men | 1 each |
| Cut straw, open country | — | 2 h | everybody, 4 for 5 men | 0.5 each |

- Two crews build two at once; three at most of each kind. Materials are paid when work begins.
- While they work, the men cannot drill, hunt or lie in wait. Those out hunting do not count as hands.
- Materials set aside for a work still count as load, and so does what is being cut.
- Stopping keeps what is finished and returns the materials of the rest. Falling back from an enemy loses the work under way.

No new kind of preparation was added, and no iron: nothing in the game would use it.

## What is asked of the player

A company of 19 eats about 4 rations a day. At Vau a palisade's timber costs 12 silver, which is two days of food, or four
hours of everybody's work in the woods. A falcata costs 9. Each merchant
brings one thing the valley does not make in numbers: Reburrus has the only mail shirt for sale.

## Balance, measured

Twelve scripted captains, six seeds each (`tools/sim_war.gd`), with and without trading (`--trade`):

| 72 campaigns | Rome held off | partial | starved | submitted | taken |
| --- | --- | --- | --- | --- | --- |
| not trading | 12 | 28 | 13 | 12 | 7 |
| trading and building | 17 | 18 | 10 | 20 | 7 |

- At the end both have about the same: 8 and 9 rations, 24 and 34 silver, 14 and 15 men.
- Captains who fight earn 100–160 silver from loot in a campaign and spend 40–75 % of it. Those who do not fight earn 12–22.
- Six seeds are few: a difference of five campaigns between the two rows is within chance.
- Captains who never fight still hold or lose by diplomacy as before; trade does not win a campaign for anybody.

Companies that only try to make money (`tools/sim_trade.gd`, 30 days, 3 seeds each): cutting wood, selling game and
carrying goods between villages all end with 0–8 silver of the 20 they began with, starving. By enumeration over every seller, mood and level of stock, the best
resale still loses money.

Known and left as it is:

- Bread is still the hard limit. A company that neither fights, helps villages nor hunts goes hungry.
- The scripted captains build little (0–1 palisades a campaign), so these figures say nothing about how strong palisades are.
- A palisade is worth little in open ground (measured in R6A.1). It matters on a road and beside houses.
- Diplomatic plans remain the safest way to hold out, as before.

## Goods catalogue, for R6C

Ids are stable and none was changed. Numbers live in `world_rules.json`, names in `strings.json` (`item.<id>`), pictures in
`looks.json`. To give a good its artwork, put the path of the texture in its `icon`. While it is empty, or the file is missing, the
drawn sign named in `mark` is used. Sizes, places and tests: [handoff for R6C](../r6c-handoff.md).

| Kind | Ids |
| --- | --- |
| food | `food` |
| material (new) | `timber`, `straw` |
| weapon | `falcata`, `lanca`, `funda`, `azagaia`, `gladius`, `pilum` |
| shield | `caetra`, `scutum` |
| armour | `pele`, `cota` |
| works | `stakes`, `fire_roll` |

The picture is shown in the market and in *For the next battle*. The spare-arms list and the warriors' page still show names only.

## Saves

The format is the same version. A save from before gets its market when it opens, and a palisade that was being built is finished.

## Performance

GTX 1060, 1600×900, vsync off, alone on the computer, against the figures taken the same way for R6A.1.

| | R6A.1 | R6B |
| --- | --- | --- |
| campaign step, waiting / marching | 0.76 / 0.80 ms | 0.75–0.79 / 0.82–0.87 ms |
| save / load | 5.1 / 9.0 ms, 83 KB | 5.2–6.3 / 8.7–10.9 ms, 90 KB |
| map, paused / marching | 257 / 176 fps | 262 / 174 fps |
| battle, 25 / 75 / 100 / 150 people | 165 / 96 / 78 / 54 fps | 162 / 95 / 76 / 52 fps |

The battle code was not touched.

## Tests

`tools/test_trade.gd` (new): deals, prices, village stores, merchants, work, battle and back, saves, words and windows. It adds up all
silver and goods in the world before and after, so nothing can appear or vanish in a deal, a robbery or a building.
These suites do not run in GitHub CI, which covers the web game only.

## Decisions taken without asking

- The company cannot rob merchants.
- Merchants do not eat from their stock on the road.
- Palisades no longer cost food, and straw balls no longer cost silver: both cost materials.
- One **Trade** button replaces *Buy food*, *Sell food* and *Smith* on the village card. Inside the village the smith and the
  keeper of the granary still sell, from the same store.

## Running it

```powershell
& "$env:USERPROFILE\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe" --path . res://scenes/micro.tscn
```

```powershell
& "$env:USERPROFILE\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path . -s res://tools/test_trade.gd
```

Windowed routes, with pictures: `-s res://tools/capture_trade.gd -- --only=merchant|chain|save --out=<folder>`. In `chain` the
scripted hands hunt, cut timber, sell, buy, build, drill, march, fight and sell the loot with the real windows. The clock is run
forward, other Romans and bandits are kept away, and one patrol is placed on the road so that somebody comes.

## Pictures

![A merchant in sight](01-merchant-in-sight.jpg)
![His goods](02-merchant.jpg)
![The market at Vau](03-village-market.jpg)
![Materials](04-materials.jpg)
![Building](05-building.jpg)
![Set down in a real battle](06-set-down.jpg)
![Report](07-report.jpg)
![Selling the loot](08-selling-loot.jpg)
