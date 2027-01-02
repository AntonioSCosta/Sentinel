# R9-B.1: calling the villages out

Branch `feat/r9b1-military-mobilisation`, on top of `feat/r10b-warfare-integration`. Experimental. A first slice: one new favour, several
warbands in one battle, and a finite reserve for Vetilius. Checked by scripts; no person has played it.

## Why

With about twenty men against a praetor of 48 at most, the company grew but the war did not. The road asked for is: small company,
warriors, alliances, warbands, mobilisation, large operations. This is the fifth step, made only out of what R9-A already has.

## What the player gets

In Villages, a community sworn to us has one more thing to ask for: **Call them out (31, 8 days)**. The button says how many and how long;
its tip says what bread it takes from whom, and what it costs; when it is refused, the tip says why.

- The men are the village's own young men, less those who wait to be recruited and a quarter who never leave. They join the warband the
  village has, or make one, under its leader, and march with the company, hold the road or guard, with the orders warbands already had.
- Eight days of bread leave with them: what the village can spare above its winter reserve, and the rest from our stores, down to two
  days of our own. They eat their own first.
- They are green: in battle a called-out band fights without the experience of a standing one.
- While Rome threatens the village they stand in front of their own doors. They fight in any battle near it and do not march away.
- It costs three favours, or trust for each one missing. Rome's suspicion of the village grows. Each dead man costs a point of trust.
- On the eighth day they go home. The dead do not. The village cannot be asked again for ten days after that.

The fields are worked by fewer hands and the walls are held by fewer men meanwhile, by the rules that were there before.

Every warband on the march with us within reach is in the battle, and not only the nearest. Each has its own place in the command bar,
under its village's name, and takes orders as a band.

## Vetilius

What he leads was never more than 48. Thirty-six men who landed with him now wait at the Via Romana. He sends for them if a battle went against
him, or if thirty villagers or more are under arms. They take three days, bring bread out of that depot, stay eight days and go back,
less their share of the dead. Nobody is ever added to them, and the strength of the company has no part in any of it. Beaten in the
field while they are still to come, he falls back to Castra Alta and is not yet finished; with nobody left to send for, he is.

What a village is afraid of when he makes his demand is still counted on the 48 they knew, so the diplomatic roads are as hard as before.

shortcut: on the road they are a date and not a party on the map, so they cannot be ambushed there.

## Is it worth it, and can it be lost

Fought by the real battle without a window, every band simply sent at the nearest enemy, in the woods by the road:

| Ours | Romans | |
|---|---|---|
| 19, the company alone | 48 | lost, 11 dead against 2 (one fight) |
| 84, three villages called out | 48, before his reserve arrives | won twice out of two, 5 dead each time |
| 84 | 72 | won three out of three, 11 to 15 dead |
| 84 | 84, the reserve with him | won two out of three, 15 to 21 dead |
| 84 | 94 | not won in two |
| 84 | 108 | lost three out of three, 34 to 50 dead |

So the reserve is 36 and not the 60 first tried, which could not be beaten. Three days pass before it reaches him: whoever gathers the villages
before he hears of it and strikes at once has the better of it. One to three fights a row: enough to see the slope, not to tune it.

## How large it gets

Ribeira can send about 30, Penedo about 25 and Vau a handful: with the company that is 75 to 95 of ours against 84 at most, so the largest
battle in this valley is around 170 people. The engine takes 500. Nothing was inflated to reach it: battles of 300 to 500 need the
communities and the Roman forces of the larger region (R7).

## Saves

Format v1. New optional fields: `war.host`; `term`, `base`, `dead0` in a warband; `muster_rest` in a settlement. Older saves open and
get the reserve when it is first needed. A save with a called-out band opened in an older version would keep those men under arms for good.

## Numbers

All in `data/campaign/micro.json`: `resistance.muster`, `resistance.favour_cost.muster`, `war.host`.

## Campaigns

`tools/sim_war.gd`, five seeds each, promises kept, fights by the coarse test adapter: these show what the campaign allows, not how a battle
goes. How each ended, and the men left in the company:

| Captain | Endings |
|---|---|
| calls the villages out (`host`) | held 16, partial 4, **broken 20**, starved 19, held 12 |
| fights with arms | partial 7, partial 4, starved 19, partial 4, starved 6 |
| guerrilla | partial 14, partial 5, partial 5, submitted 3, starved 18 |
| diplomat | held 18, held 4, starved 16, held 6, starved 21 |
| refuses Rome | partial 19, partial 18, partial 19, partial 5, starved 12 |
| looks after his men | starved 17, held 14, partial 19, held 18, starved 17 |

"Broken" is Vetilius beaten in the field: the only one in thirty campaigns, and it took a call to arms. The five strategies that do not call anybody
out ended exactly as they do without this branch, to the last man. Two hosts out of five met the reserve. Largest meetings: 80 to 103 people.
Five seeds say nothing about small differences.

The first version of the rules failed here: villages refused precisely when Vetilius marched on them, and almost never had eight days of bread to
spare. Hence the two rules about doors and about our own stores.

## Not done

- The reserve as a party on the map. Communities outside the valley. Equipment: called men bring their own and cost none of ours.
- Fatigue and carrying capacity for the called bands; only bread is counted.

## Checks

- `tools/test_muster.gd`: sons, bread and Romans counted before and after; refusals; home again; the whole road from request to result;
  told twice changes nothing; saves; both languages.
- `tools/capture_muster.gd`: the same from the Villages window to the report, in a real window, in both languages.
- Full regression of 60 suites on the final code: 59 clean. The other is the raid of seed 151 in `test_campaign_missions`, inherited from
  R10-B and explained there.
- `tools/sim_war.gd --plan=host`: whole campaigns by a scripted captain who calls the villages out.

## Play it

```powershell
& "C:\Users\joseb\sentinel-r9b1\experiments\godot-sentinel-2d\Play-Campaign-Isolated.bat"
```

Saves of its own in `%USERPROFILE%\sentinel-saves\sentinel-r9b1`. To reach it: have two villages swear, keep promises until they owe three
favours, and keep bread in the stores before Vetilius lands.
