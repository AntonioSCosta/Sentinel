# R9-A: regional resistance and political relationships

The villages now speak. They ask for what they really lack, remember a promise kept or broken, do favours for those who helped them, and can send their
own sons to fight beside Viriato. Built on the trust, fear, food, people and Roman threats that were already there.

- [Architecture audit](audit.md): what existed, what was reused, what was wrong.
- [Relationships, requests and the resistance](politics.md): the rules, the catalogue of requests, favours, warbands, the network.
- [The larger world (R7)](r7-compatibility.md): what it must supply and what it gets.

**No person has played this yet.** Everything below is automated.

## Play it

From `experiments/godot-sentinel-2d`, with Godot 4.7.2 (the first time, open the project once in the editor so that it imports):

```powershell
godot --path . res://scenes/micro.tscn
```

`V` opens the villages, `J` the journal. The first request usually comes within the first ten days, when a village runs short or Rome announces a levy.

![A request on the village's page](images/r9_2_request_en.png)
![A promise, a warband and favours](images/r9_5_warband_en.png)
![Penedo's men on guard at Vau](images/r9_6_map_en.png)

## Tests

| | |
| --- | --- |
| Godot suites | 58 run, all pass. New: `test_resistance.gd`, 131 checks |
| Scripted routes, most in a real window | 39 run. 38 pass; `play_camp_raid.gd --plan=loud` failed at its first click with four windows open, then passed 3 of 3 |
| R9-A in a window (`capture_resistance.gd`) | English, Portuguese and 1280×720: a request, a promise kept, a favour, a warband sent, saved and loaded |
| GitHub CI | covers the web game only: **none of these suites run there** |

The suites were run three times: before the last corrections, after them, and on the final code. The routes were run before two last changes: the place of a warband's label on the map, and the
price of asking beyond what is owed. After those, only the R9-A route was run again.

A click of the scripts was lost once more, in one of fifteen runs of the R9-A route, also with several windows open. It was not reproduced, and no cause was found in the game.

The playstyles also found an old defect: following on the map a band or merchant who then broke up made every step of time fail. Since R6; corrected.

```powershell
godot --headless --path . -s res://tools/test_resistance.gd
```

## Playstyles

Scripts with fixed habits play whole campaigns of 35 days: ten seeds each, before and after. They show what the rules reward, not what is fun.
Held, starved and broken are the three victories; the rest are partial results or defeats.

| Style | Before R9-A, victories (8 seeds) | Never answers | Always says no | Keeps its word when it can | Also asks beyond what is owed | Keeps its word and trades |
| --- | --- | --- | --- | --- | --- | --- |
| Diplomat | 5 of 8 | 5 of 10 | 5 | 9 | 9 | 2 |
| Envoy (oaths and gifts) | 7 of 8 | 8 of 10 | 8 | 8 | 9 | 3 |
| Refuses tribute | 3 of 8 | 0 of 10 | 0 | 2 | 6 | – |
| Cares for the villages | 2 of 8 | 2 of 10 | – | 7 | 9 | 6 |
| Fights with everything | 6 of 8 | 2 of 10 | – | 5 | 5 | 7 |
| Guerrilla | 3 of 8 | 4 of 10 | – | 2 | 4 | – |
| Waits | 0 of 8 | 0 of 10 | – | – | – | – |
| Only works for villages | 5 of 6 | 0 of 10 | – | – | – | – |

What it says:

- Waiting still loses, and repeating one friendly button no longer wins.
- Diplomacy without a battle is still a way to win, and is stronger when promises are kept. Saying no is worth the same as silence.
- Keeping every promise is not best for everyone: it takes men from the guerrilla.
- Whoever only fights wins less than before unless he also answers the villages. The dead no longer come back as recruits, and work wears off.
- **To watch in a real playtest:** calling in favours, even beyond what is owed, is a little too good for these scripts. The price went from 5 to 8 trust for each point after a first
  round in which one style won ten in ten. The numbers are `lean_trust` and `favour_cost`.
- The trading scripts spend silver and days at markets and win less with diplomacy. They are crude traders, so this says little about trade.
- Ten seeds are few: a difference of two or three campaigns is noise.

## Performance

Same computer, nothing else running, before and after.

| | Before | After |
| --- | --- | --- |
| One step of the large region | 1.63 / 1.65 ms | 1.55 / 1.68 ms |
| Map, zoomed out / in, no frame limit | 3.89 / 3.88 ms (257 / 258 fps) | 3.97 / 3.87 ms (252 / 258 fps) |

With more of everything (`tools/perf_resistance.gd`):

| Communities | Warbands | Armed parties | One step | Without R9-A | Daily requests | Save and load |
| --- | --- | --- | --- | --- | --- | --- |
| 3 | 1 | 6 | 0.79 ms | 0.82 ms | 0.03 ms | 10.7 ms, 67 KB |
| 3 | 1 | 36 | 4.31 ms | 4.50 ms | 0.06 ms | 16.4 ms |
| 24 | 8 | 10 | 2.62 ms | 2.53 ms | 0.04 ms | 22.0 ms, 269 KB |
| 48 | 16 | 10 | 3.87 ms | 3.08 ms | 0.06 ms | 28.4 ms |
| 96 | 32 | 10 | 6.38 ms | 4.97 ms | 0.08 ms | 34.9 ms, 369 KB |

Warbands cost about 0.02 ms each, with sixteen or more. Thirty extra bands of bandits cost far more than the whole resistance; that was so before, and matters to R7.

## Known limits

- The orders of a warband are a list of up to six buttons on the village's card; with a request too, the card is long.
- One allied warband to a battle.
- "Strike the road" has one waiting place, the valley's.
- A warband's leader is a name. He has no portrait, temper or story yet.
- Villages in the older large region ask and answer in the *Villages* window; the chief's own card shows it only in the valley campaign.
- The reasons behind a change of trust are recorded but not shown.
- Spanish: every new word is in the same catalogue as the rest; nothing was translated.

## Decided without the owner

1. Working for a village wears off when repeated. It changes how R2 to R6 played.
2. A dead man no longer gives his village a new recruit. Long bloody campaigns run out of men sooner.
3. A refusal is free, except with those who swore.
4. At most three requests at once and four favours owed.
5. A village may be asked for more than it owes, at a price, instead of being forbidden.
6. Penedo's warband counts among its sons, so Penedo has fewer recruits after the oath. Old saves are converted the same way.
7. The network is a line in an existing window, not a screen.
