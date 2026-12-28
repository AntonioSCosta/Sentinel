# R5E — Battle deployment

Built on R5D (PR #85). **Nobody has played this yet**: everything below was measured or driven by scripts.

![Forming up for an ambush, English, 1600 × 900](01-ambush.jpg)

## What was there before

The audit, before any change:

| Part | In R5D |
|---|---|
| Preparation | A pause at the first instant, with one palisade **or** one straw ball, free, every time |
| Placing the bands | Not possible. Orders given during the pause started to be marched when it ended |
| Which battles | Ambushes and battles the player went looking for. Villages and forts had none |
| Starting positions | Fixed by the ground: three posts and Viriato |
| Formations, turning, drag preview | There since R5C, in battle only |
| Enemy visibility | The fog worked in open battles. In a fort every guard was visible from the start |
| Ambush | A morale shock and hidden men. Nothing about where they hid |
| Request, result, save | Said who had the initiative, not how much time there was |

So most of it could be reused: formations, slots, drag, turning, previews, the works themselves, the request and the save.
What was missing was the time to use them.

## What it does now

Before the first blow the company forms up. Nothing moves: no clock, no blows, no weariness, no campaign time.
The men on screen are the men of the battle, standing where they will start. **Begin Battle** ends it, once.

### How much time there is

| Situation | Time | Why |
|---|---|---|
| An ambush of ours, a battle we went looking for | Full | We chose the moment |
| Assault on a fort or a camp | Full | We chose the hour. Outside the walls |
| A village, and we were there before the raiders | Full | The road was watched |
| Romans watched for four hours or more, and we stayed | Full | We chose to stand |
| Romans seen coming for an hour and a half or more | Little | The bands can be put in order where they stand. Nothing can be built |
| Seen later than that, or not at all; a village reached late | None | The fight is already on |

- **The campaign card says it before the player decides**, with the reason: *"Time to form up. You are lying in wait: place every man where you want him."*
- **So scouting now buys something.** Men on watch, hills, weather and night decide how early Romans are seen, and that decides whether there is time.

### Where

A line on the ground shows where men may stand. It is worked out for each battle, on any ground:

- everywhere the bands could have walked to, as far as the situation allows; a larger company gets a little more;
- never through a wall, never up to the enemy, never into a camp;
- in an ambush, along both sides of the road; in an open battle, not past our own half; in a village, among the houses;
- palisades and straw balls may go somewhat farther out than men.

### Controls

```
Click          Choose a band, or Viriato       Drag         Put it there
Shift, box     Choose several                  Right drag   Put it there, facing that way
Q  E           Turn 15 degrees                 Tab          Line, compact, loose
-  =           Narrower, wider                 6  7  `      Hand to hand, ranged, everybody
0  F           Look at Viriato, at the band    Wheel, arrows, middle drag   Look around
P  B           Palisade, straw ball            Right click on one           Take it back
Space          Begin Battle
```

![A place that is refused says why](02-refused.jpg)

- Green outlines show each man's place. Red ones come with the reason: too close to the Romans, outside the ground, no room.
- Bands given a wider formation stand aside for each other.
- **Reset Deployment** puts back everybody and everything.
- **Allies** (Penedo's warband, a village's men) show whose they are. They can be shifted a little, not sent across the field.
- **Hidden enemies stay hidden.** The panel, the map and the refusals never give away men nobody has seen. In a fort, the garrison is shown only where our men can see it, or if it was scouted in the last six days.

![Turned towards the road](03-turned.jpg)

### Preparations are paid for

![Stores: what can be built for the next battle](04-stores.jpg)

| | Where | Cost | Time | Weight |
|---|---|---|---|---|
| **Palisade** | Woods, hills, refuge, or any village that deals with us | 2 rations | 4 hours | 8 |
| **Straw ball** | A village that deals with us | 4 silver | 2 hours | 4 |

- Built beforehand in **Stores**, three of each at most. They are carried, and slow a loaded company.
- In the deployment: how many there are, how many are left, take back at any time.
- **Setting one down reserves it. Beginning the battle commits it.** If we keep the field, what was not pulled down or burnt comes home. If we lose it, everything set down is lost. What was never set down stays with the company.
- The battle's report says what was used up.
- **The free palisade and the free straw ball are gone** from the campaign. The free skirmish still has one of each.

![A palisade, turned, and a straw ball](05-works.jpg)

## Other situations

![A village reached in time](06-village.jpg)

*A village reached in time. Its own men stand apart, marked as allies.*

![A fort: only what can be seen from outside](07-fort.jpg)

*Outside the fort. "5 + ?" is what can be seen from here.*

![Seen coming, little time](08-warned.jpg)

*Seen coming: the bands can be put in order, nothing can be built.*

![Surprised: the fight is on](09-surprised.jpg)

*Surprised: no deployment, and the reason on the briefing.*

![After: the battle starts from there](10-begun.jpg)

*The battle begins from the places chosen.*

![Back on the map](11-report.jpg)

*Back in the campaign: losses, spoils, and what was used up.*

## Does it change the battle?

The same 19 men, the same 22 Romans, the same orders, on the same grounds. Only the places differ. Nobody plays Viriato, so the
chances are lower than a player's. 

| Situation | Drawn up | Won | Our dead of 19 | Battles |
|---|---|---|---|---|
| **Ambush** in woodland | As the company arrives | 79 % | 5.4 | 24 |
| | Moved close to the road, in cover | 75 % | 6.5 | 24 |
| | Moved close, in the open | 46 % | 7.6 | 24 |
| | Far back | 36 % | 7.8 | 22 |
| **Open ground**, slingers | As the company arrives | 33 % | 7.3 | 24 |
| | Slingers behind the line | 64 % | 5.9 | 22 |
| | Slingers in front | 42 % | 8.0 | 24 |
| **Open ground**, formation | Line | 64 % | 5.9 | 22 |
| | Compact | 27 % | 6.9 | 22 |
| | Loose | 27 % | 5.5 | 22 |
| **Rocky ground** | As the company arrives | 33 % | 7.4 | 12 |
| | On the high ground | 33 % | 7.8 | 12 |
| **Standing still**, Romans come to us | No palisade | 100 % | 3.4 | 24 |
| | Palisade across the front | 96 % | 4.1 | 24 |
| | Palisade before the slingers | 100 % | 4.5 | 24 |
| | Palisade well ahead | 75 % | 4.8 | 24 |

The same wins vary by some 10 points from one set of twelve grounds to the next, so only the large gaps mean anything.

What it says, and what it does not:

- **Slingers need men in front of them.** The clearest result.
- **An ambush is lost by a bad place, not won by a clever one.** Where the company lies when it arrives is already good. Moved into the open or far from the road, it wins about half as often.
- **A line is the safest way to receive a charge** on open ground. Compact and loose need a reason.
- **High ground made no difference** in these battles. The bonus is real, but the hill is often out of the way.
- **A palisade did not help.** Men who hold their line beat these Romans without one, and a palisade in front gets in their way. It stops carts, which is what it was made for. At its price it is **not worth buying for an open battle**, and that needs a decision: see below.
- **Holding the line and letting them come** is by far the best plan of all: 100 % against 33 % to 64 % when attacking. I did not measure whether R5D was the same.

No bonus was added to make any of this true.

## The "never fight" campaign

R5D found that a script which swears three villages and avoids battle won 24 times in 24. I took it apart.

| What it used | Verdict | Done |
|---|---|---|
| Penedo's warband struck the same road again and again, and Rome never searched it | A broken rule: our own ambushes are searched for after the first | The place is now searched for a week. A band sent there is beaten off |
| Each robbed convoy took five men from Vetilius, as if it never arrived. It did arrive, with fewer supplies, which already cost him | Counted twice | Only a convoy that never arrives costs him men |
| Closed gates always hold once a village trusts us fully, and daily help brings it there | **A design question, not a defect** | Left alone |

After the two repairs the script still wins (6 of 6), but later, against 43 or 44 Romans instead of 28, and ends with between 4 and 19 men and
no food. I tried making Rome answer closed gates more harshly: it hurt the campaigns that fight more than the one that does not, so I took it out.

**What is left to decide:** what Rome does against a valley that shuts its gates and never fights. Winning by diplomacy should stay possible.
I would give Vetilius a siege, or let him burn the fields outside the gates. That is new content, so it waits.

How the scripted captains ended, six campaigns each, before and after:

| Captain | R5D | R5E |
|---|---|---|
| Arms | 3 starved, 2 partial, 1 broken | 4 starved, 2 partial |
| Guerrilla | 3 partial, 3 submitted | 2 partial, 2 starved, 2 submitted |
| Hunger | 2 partial, 2 starved, 1 submitted, 1 broken | 5 partial, 1 starved |
| Newcomer | 3 broken, 3 partial | 6 partial |
| Warden | 4 taken, 1 broken, 1 partial | 4 taken, 1 partial, 1 starved |
| Seven others | | The same |

"Partial" is a partial victory; "starved" and "broken" are Vetilius starved out or beaten, full victories; "submitted" and "taken" are defeats. Fights and length are about the same.

## Performance

GTX 1060, 1600 × 900, no frame limit.

| People in battle | 25 | 50 | 75 | 100 | 120 | 150 |
|---|---|---|---|---|---|---|
| Forming up, open | 189 fps | 145 | 127 | 108 | 102 | 90 |
| Forming up, woodland | 116 | 95 | 85 | 77 | 75 | 70 |
| Battle, open | 162 | 104 | 86 | 71 | 63 | 48 |
| Battle, woodland | 141 | 105 | 76 | 63 | 58 | 49 |
| Battle, open, in R5C | 167 | 118 | 99 | 76 | 65 | 53 |
| Battle, woodland, in R5C | 135 | 102 | 74 | 65 | 59 | 49 |

Open ground reads 3 to 13 % lower than in R5C. Other programs were running during my measurement, so I cannot say whether that is real.
A battle opens in 275 to 439 ms.

- Working out where men may stand: 3 to 12 ms, once.
- Dragging the whole company: 4 ms a frame at 150 people.

## Tests

All 51 Godot suites pass. One, `run_tests`, failed a 2 ms time limit while five others ran beside it, and passed 96 of 96 alone.

- New `test_deployment`, 89 checks: which situations allow it, nothing moving before the start, legal and illegal places on 24 made grounds and in villages and forts, moving, turning, widening, Viriato, allies, hidden enemies, works bought, set down, taken back and never spent twice, saving and loading with a battle waiting, the panel and its keys.
- New `capture_deployment` and `capture_deployment_campaign`: a real window with real clicks, keys and drags. Scripted, **not a human playtest**.
- New `measure_deployment`: the table above.
- Checked at 1280×720, 1366×768, 1600×900 and 1920×1080, in English and Portuguese: no panel leaves the screen or covers another.

Old tests that changed, and why:

| Test | Change |
|---|---|
| `test_guerrilla_actions` | A straw ball no longer replaces the palisade: both can be set down |
| `test_battle_command` | The turn buttons are always there, dimmed when they do nothing. Its campaign battle now brings a palisade, since they are no longer free |
| `test_hybrid_scene_load` | The battle opens in the deployment, so the test begins it first |
| `test_war` | A robbed convoy is not a lost convoy |

The GitHub checks do not run the Godot suites.

## Try it

In `experiments/godot-sentinel-2d`, with Godot 4.7.2:

```powershell
$godot = "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe"
& $godot --path . res://scenes/micro.tscn
& $godot --headless --path . --script res://tools/test_deployment.gd
& $godot --path . --script res://tools/capture_deployment.gd -- --only=ambush
```

1. **I**, build a palisade. Let four hours pass.
2. March to the road south of Vau, **A** to lie in ambush, wait for a patrol.
3. Read the card, choose Fight, then Form up. Drag the bands, set down the palisade with **P**, press **Space**.
4. Then follow a patrol across open ground, and let another one surprise you at night. Compare.

## Yours to decide

- **Palisades in open battle.** Cheaper, stronger, or only for convoys and villages? I left them as they are: no bonus to make a number look better.

## Decided without asking

- **An hour and a half of warning gives a little time, four hours all of it.** With half an hour almost every meeting counted as "warned".
- **A palisade costs food, not timber.** There are no materials yet (R6B). Two rations are what the men eat while they build.
- **Orders may be given while forming up.** They are carried out when the battle begins.
- **The night raid on a camp has no deployment.** It keeps its own plan.
- **No going back** from the battle to the deployment, and none for a second battle in the same place.

## Known limits

- The praetor's marching camp still shows its whole garrison. Only forts have fog.
- Allies follow orders in battle as freely as in R5C. The limit is only while forming up.
- Spacing between men comes from the formation. There is no separate control.
- Straw balls still work best on slopes. On flat ground they roll a short way.
