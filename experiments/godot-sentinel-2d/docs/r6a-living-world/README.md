# R6A — Living world and hunting

Built on R5E (PR #86). **Nobody has played this yet**: everything below was measured or driven by scripts.

![The valley, with the game we know of marked on it](01-map.jpg)

## What was there before

| Part | In R5E | Used for |
|---|---|---|
| Map | 1 km cells with a terrain, roads, rivers, sites | Where animals live, where bandits hide |
| Parties | Romans only: patrols, convoys, the praetor, each with men, a place, a path and a purpose | Bandits and travellers move by the same code |
| Intelligence | Sight, weather, night, tracks, rumours, "as last seen" | Bandits are seen, lost and heard of in the same way |
| Encounters | Contact, frozen request, battle, checked result, applied once | Bandits use all of it |
| Work that takes hours | Drill, building | A hunt is a third kind |
| Food | Villages, convoys, raids | Nothing came from the land itself |

No second simulation was added. Two new files hold the rules, `hunting.gd` and `outlaws.gd`; every number is in `data/campaign/micro.json`.

## Hunting

**G**, or the alert that appears when food is short and there is game about.

![Who goes, after what, and what to expect](02-hunt.jpg)

| | Lives in | Hours | Rations each | Best with | Danger |
|---|---|---|---|---|---|
| **Hare** | Open fields, some in the hills | 2 | 0.5 | Sling | None |
| **Red deer** | Woods, some in the hills | 5 | 3 | Javelins | None |
| **Wild boar** | Deep woods, more by water | 4 | 4 | Spear | A man may be gored |

- **The land is divided into grounds of 3 km.** What a ground holds comes from its terrain. What is taken is missed there, and comes back over 16 days. Looking, leaving and returning, saving and loading change nothing.
- **The company knows only what it has read**, on the day it read it. Scouts and born hunters also read the grounds around.
- **Up to six go**; Viriato stays. The best are chosen already and can be changed. Weapon, health, tracks and bad weather all count.
- **The company waits.** No drill, building or ambush meanwhile. If a fight comes, the hunters are not in it. They can be called back, with nothing.
- **It ends** well, in part, with the animals escaped, with none found, or with somebody hurt.

![A good day: a boar, and nobody hurt](03-good.jpg)

![Back with a boar, and a man gored](04-gored.jpg)

![A ground hunted out](05-empty.jpg)

**Does it break the hunger?** One ground, hunted all day, every day, by the six best men:

| Company | Days 1 to 8 | Days 9 to 16 | Days 17 to 24 | Eaten |
|---|---|---|---|---|
| 10 men | 1.7 to 2.1 a day | 1.3 | 0 to 0.4 | up to 1.5 |
| 19 men | 2.2 to 2.6 | 0.4 to 0.8 | 0 | 1 to 1.5 |
| 38 men | 1.7 to 2.6 | 0.8 to 1.3 | 0 to 0.5 | 2.5 |

These companies sat in the woods, where born hunters already find part of the food. Marching in the open, 19 men eat about 4 a day.
A hunt brings about one ration on average. It is help for a bad week, not a way to live.

## Bandits

![A band in sight](06-band.jpg)

- **Where they come from.** The war begins with 26 homeless men in the hills. A band is made from them and from nobody else. The number grows only when a village burns, a man deserts or a beaten band scatters. Two bands at most.
- **What they do**, seen or not: keep to the woods, steal from villages without a guard when hungry, wait by the road, rob travellers and poorly guarded carts, and go home. The village they rob loses that food, and tells us which way they went.
- **Whom they fear.** They run from whoever is stronger. After three hours they tire, so a pursuit can catch them. They attack only a company weaker than themselves, away from villages.

![What can be done about them](07-card.jpg)

| Choice | Price | What follows |
|---|---|---|
| **Fight** | Men | Their arms and food, once. Every village they robbed trusts us more |
| **Withdraw** | Nothing | They go on stealing |
| **Give food, or silver** | About a third of a ration, or 0.8 silver, a man | Five days of peace for us, not for the villages. Beat them later and it can be won back |
| **Warn them off** | We must be 1.6 times as many | Six days of peace for everybody |
| **Take in some** | Fame 12, and be as many as they are | Up to four men with their own arms and little loyalty. The villages they robbed think less of us |

**The battle** uses the existing field, orders and deployment. The difference is in the men: knots of eight at most by weapon, loose, no centurion,
quick on their feet, and they run after losing a third to a half, where Romans stand much longer. Twelve test battles against 10 to 22 of them lasted 16 to 58 seconds.

![A battle in deep woods](08-battle.jpg)

![What it cost and what it brought](09-report.jpg)

## Travellers

![Travellers](11-travellers.jpg)

People of one village walk to another every few days. Walk up to them and either **ask** what they saw, or **give them bread**, which their people hear about when they arrive.
Bandits may reach them first. They are the only independent Lusitanians for now, and never join by themselves.

## Other pictures

![Settled with food](10-paid.jpg)

*Paid off: the food changes hands and nobody dies.*

![Loaded again](12-loaded.jpg)

*Saved with hunters out, a ground half emptied and a band about, and loaded.*

![The journal of an ordinary campaign](13-campaign.jpg)

*Thirteen days through real clicks and keys, with nobody placed by the script: 7 hunts, a drill, two battles won against Romans, two thefts by bandits. The company ended hungry and lost men: the scripted captain is a poor one.*

## 144 scripted campaigns

Twelve captains, six campaigns each. "Alone" means bandits and hunting exist and the captain ignores both. "Both" means he hunts when short of food and goes after bands he can beat.

| Captain | R5E | R6A, alone | R6A, both |
|---|---|---|---|
| Arms | 6 good | 6 good | 6 good (3 without losing a village) |
| Carer | 6 good | 3 good, **3 lost** | 6 good (1) |
| Diplomat | 6 good (1) | 6 good | 6 good **(5)** |
| Guerrilla | 4 good, 2 lost | 5 good, 1 lost | 4 good, 2 lost |
| Hunger | 6 good | 6 good | 5 good, 1 lost |
| Newcomer | 6 good | 6 good | 6 good |
| Refusal | 6 good | 6 good | 6 good (2) |
| Road | 3 good, 3 lost | 4 good, 2 lost | 3 good, 3 lost |
| Warden | 2 good, 4 lost | 4 good, 2 lost | 6 good (1) |
| Wanderer | 1 good, 5 lost | 1 good, 5 lost | 1 good, 5 lost |
| Idle, reckless | 12 lost | 11 lost, 1 good | 12 lost |

"Good" counts partial and full victories; in brackets, how many kept all three villages. Six campaigns a captain is few: differences of one or two mean nothing.

- Hunting when hungry: 10 to 41 hunts a campaign, 15 to 45 rations, 0 to 2 men hurt.
- Bandits: met 2 to 6 times by captains who look for them, 0 to 3 by those who do not. They rob a village 1 to 5 times if ignored.
- **Hunting alone changed no result** in the three captains where I separated the two. **Beating bandits did**: the diplomat kept every village in 4 of 6 campaigns instead of 0 or 1. It costs battles the diplomat never fought before.
- **Ignoring bandits has a price.** The carer, who never fights, went from no defeat to 3 in 6: probably because robbed villages have less to give. Going after bandits cut the thefts to between 1 and 2.5 a campaign.
- Campaigns get longer: 61 minutes instead of 45 for Arms, 42 instead of 21 for the diplomat, by the script's estimate.

## Performance

GTX 1060, 1600 × 900, no frame limit, one version after another.

| People in the battle | R5D | R5E | R6A |
|---|---|---|---|
| 25 | 157 fps | 166 | 165 |
| 50 | 113 | 113 | 112 |
| 75 | 96 | 92 | 94 |
| 100 | 74 | 74 | 72 |
| 120 | 63 | 62 | 63 |
| 150 | 49 | 52 | 51 |

No difference between the three. The campaign map, paused and marching: 245 to 263 and 166 to 170 fps in R5E, 254 and 145 to 165 in R6A.
It was 20 % slower until the animal signs were drawn as one picture each.

| Campaign | R5E | R6A |
|---|---|---|
| One step (a quarter of an hour) | 0.6 ms | 0.85 ms |
| New campaign | 2 ms | 5.5 ms |
| Save, load | 5 ms, 8 ms | 6 ms, 10 ms |
| Size of a save | 73 KB | 83 KB |

## Tests

- All 52 Godot suites were run on the finished code. 51 passed. `run_tests` missed a 2 ms time limit while five others ran beside it, and passed 96 of 96 alone.

- New `test_living_world`, 153 checks: where animals live, emptying and refilling, who may hunt, weapons, time, food, injuries, being called back, a fight while they are out; bands moving, stealing, fleeing, daring, never made out of nothing; three real battles on made ground with every man, weapon and ration counted; the four ways to settle; travellers; saves, older saves and battles waiting; words in both languages; the windows.
- New `capture_living_world`: six routes in a real window with real clicks and keys. Scripted, **not a human playtest**. Also at 1280×720 and 1366×768, and in Portuguese.
- `sim_war` can now hunt and deal with bandits.
- No old test had to change.
- A defect the old tests caught before this was published: a garrison attacked without Viriato did not fight. Repaired.

The GitHub checks do not run the Godot suites.

## Try it

In `experiments/godot-sentinel-2d`, with Godot 4.7.2:

```powershell
$godot = "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe"
& $godot --path . --import
& $godot --path . res://scenes/micro.tscn
& $godot --headless --path . --script res://tools/test_living_world.gd
```

1. New campaign. The alert says there are hares: click it and send four men.
2. March north of Penedo, into the woods. **G**: deer and boar. Hunt twice and look at the signs again.
3. Go on with the war. When a village says it was robbed, look for the band on the map, click it and follow it. Try the fight once and another choice the next time.
4. Post two men in the village they rob, and see whether they come back.

## Decided without asking

- **Hunting is an order, not a scene.** A playable hunt needs running animals, their fear and their deaths, in pictures and behaviour that do not exist here. It would be a version of its own.
- **No wolves.** They give no food, so they would only be another enemy.
- **Bandits speak of nothing but terms.** No names, no dialogue.
- **Beating bandits does not trouble Rome**, and does not count in the war.
- **Bandits do not attack beside a village**, so a tired company has somewhere safe to go.
- **The hunt does not stop the clock.** If the only man fit for battle is Viriato and the rest are out, Romans who arrive find him alone.

## Known limits

- Animals are signs on the map, not creatures one can see.
- Bandits wear our men's figures, browner. There is no art of their own.
- One band is about all the player meets at a time; the valley is small.
- Older saves open with a band and full grounds.
