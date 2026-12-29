# R5D — Campaign screen, garrisons and the wounded

Built on R5C (PR #84). **Nobody has played this yet**: everything below was measured or driven by scripts.

![The campaign map, English, 1600 × 900](01-map.jpg)

## What was wrong

| In R5C | Now |
|---|---|
| One line of words at the bottom right mixed time, orders, windows and language | Each kind has its own place (see below) |
| A village showed more than eleven equal buttons | Four named groups: People, Stores, Our men, Place |
| After leaving the wounded, the game said only "5 are mending at Vau" | Who, where, how hurt, when he should be ready, and a button that opens the village |
| Nothing said they were ready. They rejoined only if time ran while the company stood in the village | An alert when they are up, and a "Take back" button that works at once |
| Leaving men showed "+5 Recovered, −5 Warriors" over the map | "5 stay in the village" |

The recovery itself worked: men mended at the right speed and came back. **What failed was that nobody told the player.**

![R5C: a village](02-before-village.jpg)

*R5C, before. The orders and windows are the words at the bottom right.*

![R5C: the company, with five men away](03-before-company.jpg)

*R5C, before. The five wounded are a number in a sentence.*

## The new screen

| Where | What |
|---|---|
| Top left | Date and weather |
| Top middle | Time: pause, speeds 1–4, wait for news |
| Top right | The company in numbers: men, wounded, away, food, silver, Rome's mood. Each explains itself under the pointer |
| Left | Alerts: at most six, worst first. A click goes to the place |
| Bottom middle | Orders to the company: Rest, Lie in ambush, Halt. The one in force is lit |
| Bottom right | Windows: Company, Stores, Villages, Journal |

- Every window opens with a click or its key, and closes with the cross or Escape.
- Checked at 1280×720, 1366×768, 1600×900 and 1920×1080, in English and Portuguese: nothing cut, nothing overlapping.

![The Villages window at 1280 × 720](14-small-screen.jpg)

## The wounded, from the battle to the ranks

Driven by script with real clicks and keys: a village defence won, 13 of 17 hurt.

1. **Choose.** "Wounded (13)", then "Leave to mend". Two clicks.

![Thirteen wounded chosen](04-wounded-choose.jpg)

2. **Find them.** Company, "In the villages": name, place, health, day he should be ready.

![In the villages](05-wounded-away.jpg)

3. **Hear of them.** "13 men at Vau are ready to come back". The click opens the village.

![Ready](06-wounded-ready.jpg)

4. **Fetch them.** March there and take them back. The same 13 men, with the same arms and the same past.

![Back in the ranks](07-wounded-back.jpg)

## Garrisons

| Rule | Value |
|---|---|
| Where | Friendly villages take 5 men, committed ones 10. Never Viriato |
| How | In the village: choose the men, or drag them across |
| Price | They no longer march or fight with the company, and the village feeds them |
| Hunger | With nothing above its winter reserve the village feeds nobody. The guards lose heart, then go home |
| If you are there | They stand in your line, with their own arms and wounds |
| If you are not | They fight with the villagers. You get a runner first, and the result after |
| Bringing them back | Only in person. From afar you see the last word you had |

![Choosing: what changes is shown before the click](08-garrison-plan.jpg)

![From afar: nothing can be ordered](09-garrison-afar.jpg)

![Taking two back](10-garrison-recall.jpg)

### A garrison in a real raid

Eight men at Vau, the company at Ribeira:

![The runner](11-runner.jpg)

![The result](12-result.jpg)

They could not hold. Six Romans fell, Tautalo died, and the village lost 3 of 100 food. The company went back and left two fresh men.

![Reinforced](13-reinforced.jpg)

### What a garrison is worth

24 Romans against sworn Vau, company away, experienced men, 24 seeds a line:

| Guards | Village held | Stores kept | Ours dead, of all sent | Romans dead |
|---|---|---|---|---|
| 0 | 0 of 24 | 78 % | 0 | 0 |
| 2 | 0 of 24, they hide | 79 % | 0 | 0 |
| 5 | 0 of 24 | 92 % | 23 of 120 | 105 |
| 10 | 18 of 24 | 99 % | 11 of 240 | 275 |

Two men are wasted. Five save the grain at a price. Ten hold, and that is half the company.

## The network

**Villages** (V) shows the three communities side by side: trust, fear, threat, villagers who would fight, stores, our men, the last events. On the map, a shield or a cross with a number marks where our men are.

It is a first step. There is no local leader, no order by messenger and nothing to build.

## What was reused

- **One list of men away.** V0.10b.1's list of the wounded now also holds the guards, each marked with his duty. A man is in the company or in one village, never both.
- **Raids, runners, village food, militia, trust, spoils and the strength comparison** are the existing ones.
- **Saves are still version 4.** Older ones load; the new facts are optional.
- **New code:** `garrison.gd` for the rules and three small files for the screen (alerts, journal, villages). `hud.gd`, `site_actions.gd` and `company_panel.gd` were rearranged, not replaced.

## A fault found on the way

**Penedo's men could rob the same convoy three times in a row.** Each robbery took five men from Vetilius's column. It dates from R2. Now a convoy is robbed once, and `test_war` proves it.

## The campaign as a whole

Twelve ways of playing, six campaigns each, played by scripts that never use garrisons:

| 72 campaigns | R5C | R5D |
|---|---|---|
| Victory | 21 | 19 |
| A divided valley | 23 | 25 |
| Defeat | 28 | 28 |

The two victories lost are the convoy correction.

**An old weakness shows up here, and it is not fixed.** A script that swears the three villages, sends Penedo's men to the road and **never fights** wins 24 campaigns of 24. It does the same in R5B. Rome's column wears itself out at closed gates. It needs its own balance work.

Garrisons do not cause this: with 6 guards in each village and no fighting, the result is the same 24 of 24. A more ordinary script, which also fights, wins 11 of 24 without guards, 17 with three in each village and 24 with six. The last one is left with nine men, stops fighting, and so falls into the same weakness.

## Cost

The campaign screen takes 0.54 ms a frame, against 0.33 in R5B. A frame at 60 a second has 16.7. Battles are untouched.

## An honest reading

- **Is the campaign easier to understand?** Probably. Unrelated things are apart and the game now says what it used to hide. The screen also shows more, so a new player may read less of it.
- **Can the player find and fetch the wounded unaided?** Every step is now visible and leads to the next. Only a person can confirm it.
- **Do garrisons create decisions?** Yes, one: grain and people against marching strength. Few men are wasted and many leave the company weak.
- **Does the resistance feel more lasting?** A little. Men with names stay behind, and may die there. The villages themselves do not change.
- **Too much micromanagement?** Not by count: two clicks to leave or take back a group. Changing a guard's arms is the clumsy part: take back, change, post again.
- **Ready for R6?** Technically yes. First, one person should play R5C and R5D, and the "never fight" weakness should be decided.

## Tests

**All 50 suites pass** (28 December 2026). `run_tests` has a timing test that fails when six suites run at once; alone it passes, 96 of 96.

- New: `test_garrisons`, 115 checks (posting, taking back, food, raids with and without Viriato, losses, saves, windows, alerts, words).
- New: `capture_campaign`, which plays the workflows above in a window with real clicks, keys and drags.
- `test_company` calls the daily care by its new place. It checks the same things.
- `sim_war` accepts `--guards=N`.

The GitHub checks do not run the Godot suites.

## Controls

In the game: **?**

```
Click          March there. On a known Roman: follow him
Right click, H Halt          R  Rest         A  Lie in ambush
Space          Pause         1-4  Speed      T  Wait for news
Tab            Company       I  Stores       V  Villages      J  Journal
Esc            Close         C  Follow the company
Wheel, + -     Zoom          Arrows  Look around
B              Place names   M  Atlas        N  Light
F5 / F9        Save / Load   F1  Help
```

## Try it

In `experiments/godot-sentinel-2d`, with Godot 4.7.2:

```powershell
$godot = "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe"
& $godot --path . res://scenes/micro.tscn
& $godot --headless --path . --script res://tools/test_garrisons.gd
& $godot --path . --script res://tools/capture_campaign.gd -- --only=garrison
```

1. Win or lose a fight, go to Vau, press **V**, choose "Wounded", leave them.
2. March away. Look at **Tab**, "In the villages".
3. Wait for the alert, go back, take them.
4. Post five or more men where Rome is about to collect, and leave.

## Decided without asking

- **V opens the villages.** Place names moved to B.
- **Viriato can never be a guard.** Nothing stops the player from leaving every other man behind.
- **A guard who mended stays a guard.** A wounded man left to mend still joins by himself when the company stays in his village.
- **Men too few to fight hide** instead of dying.
- **The game says what a garrison could do before the click**, against a raid of 24.

## Known limits

- The runner arrives at once, as all news has since R2.
- The forecast is always against 24 Romans, not against the band actually coming.
- "Committed to the cause" is how a village feels; "undecided", at the top, is whether it has sworn. The two can appear together and may confuse.
- The village panel can cover labels on the map, as before.
- Guards in a poor village go hungry. A script that posts six men everywhere without looking at the stores loses about three a campaign to desertion. The window shows how many days the village can feed them, and an alert comes before they leave.
