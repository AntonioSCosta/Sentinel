# R6A.1 — Gameplay refinement

Follows the owner's playtest of R5E and R6A. Nothing here is a new system: the battle engine, the campaign step and the save
format are the ones already in the game. Automated runs and captures below are not human playtests.

## What was wrong, and why

| Complaint | Cause found in the code |
| --- | --- |
| Forming up is restrictive | The ground was a flood of steps from the posted bands. In a planned battle it covered 8–18 % of the walkable field, 5–9 % with little time. At 100 and 150 people the company could not even be placed where it already stood (12 of 12 fields). |
| Ambush on one side only | The same flood, cut by circles round the enemy column. The far side of the road got 0–120 tiles unless a random pincer had posted a band there. |
| Warriors overlap | `project_passable` could send several men to the same open tile, and starting posts were never checked against each other: some began 0–10 px apart. |
| Convoy ambush unintuitive | Clicking the carts only followed them. Neither their direction, nor a destination, nor a place to wait was ever shown. |
| Battles end without a reason | `_check_end` closed the battle in the same tick the last enemy band broke, the result was sent at once, and plain battles carried no reason at all. The report covered a field darkened by 72 %. |
| No way out of a village | The only way was to walk to the edge and press E. Escape did nothing outside a conversation, and Enter on a lit answer closed the talk instead of giving that answer. |
| Too much text | 107 words stood on the map and 177 in the stores without anybody asking for them. |

## What changed

**Forming up** (`deployment.gd`). A prepared ambush owns both sides of the road, except the road and the ground right beside the
column. The area grows with the size of the company. `T` forms everybody up without overlaps; `Reset` undoes. One band cannot be
split in two: three bands and Viriato are placed independently.

| | before | after |
| --- | --- | --- |
| ambush, share of the field | far side often 0 | 51–72 %, both sides, 36 of 36 fields |
| planned battle | 8–18 % | 18–26 % |
| little time | 5–9 % | 7–15 % |
| men closer than 14 px at the start | many | none, up to 150 people |

**Ambushing carts** (`waylay.gd`, `convoy_panel.gd`). Carts in sight → alert → panel with what is known of them and numbered places
ahead of them, each with how long they take to get there and whether the company can be there first and hidden → one click sends
the company → it lies in wait → forming up. If it fails, the game says why and pauses. Only what the company has seen or been told is used: the
destination is named only when the journal or a village named it, and nothing on the map is moved to make it work.

**The end of a battle** (`hybrid_sim.gd`, `hybrid_main.gd`, `hybrid_hud.gd`). When the last enemy breaks, the outcome and its reason
appear over the living field, and the battle goes on until **End battle** (Enter), or 60 s.

| In those 60 seconds | |
| --- | --- |
| decided | verdict, reason, state of the village, camp or cargo |
| still counts | everybody who falls, on both sides; arms only from men who really fell |
| does not count | experience for striking men who run |
| cannot happen | the enemy rallying, a second result, a different outcome |
| no pursuit | defeats, retreats, and wins with enemies still standing in order: a word over the still field, then the report |

A victory in which more ran than fell is called "Enemy routed".

**Leaving a village**. Tab, Escape or the button ask first, from anywhere; Enter leaves, Escape stays. Tab does not interrupt a
conversation. The ruins of Oxthraca ask too, and say how many hours the visit has taken.

**Text**. Words standing on the screen (labels, not buttons), same moment of the same campaign:

| | map | men | stores | encounter | village |
| --- | --- | --- | --- | --- | --- |
| before | 107 | 264 | 177 | 62 | 17 |
| after | 73 | 228 | 120 | 26 | 8 |

Explanations moved to tooltips. Advice and news stay for twelve campaign hours and are then in the tooltip and the journal.
Costs, refusals and warnings are still written out.

## Palisades: what they are worth

Measured with scripted orders against 24 Romans, three seeds each, so only a direction and not a balance figure.

- In open ground, almost nothing: a palisade is 96 px long and men walk round it. That is physics, and no bonus was added.
- It stops carts on a road (they halt six seconds to pull it down). That was already so.
- In a village it did not help either: three across the approach changed nothing (granary lost 38 % → 48 %).
- New: beside a house or the granary it covers it, and raiders must tear it down (24 s for four men) before they can work there.
  With the company standing by the people, a grain raid went from 0 of 3 held to 2 of 3 with one palisade.

Limits: raiders do not choose an uncovered house instead, and a palisade cannot be mended or raised during the battle.

## Performance

GTX 1060, 1600×900, vsync off, each version alone, one after the other.

| | R6A | R6A.1 |
| --- | --- | --- |
| campaign step, waiting / marching | 0.71–0.75 / 0.78 ms | 0.76 / 0.80 ms |
| save / load, 83 KB | 4.8 / 8.6 ms | 5.1 / 9.0 ms |
| map, paused / marching | 211 / 150 fps | 257 / 176 fps |
| battle, 25 / 75 / 100 / 150 people | 165 / 94 / 72 / 51 fps | 165 / 96 / 78 / 54 fps |

Differences this small are within what two runs of the same version show. The R6A battle figures are the ones
measured for its own pull request on the same computer; everything else was measured again, one version after the other.

## Known failures that were there before

Two routes of the older world fail in the same place, with the same numbers, on R6A: `journey_v07.gd` (Vau has no rumour of
Oxthraca to tell) and `e2e_campaign_raid.gd` (the scripted band leaves the camp with no arms).

## Decisions taken without asking

- The destination of a convoy counts as known when the journal or a village has told it.
- 60 s of aftermath, no experience in it, and no added campaign time.
- Advice and news leave the map after 12 h.

## Running it

```powershell
& "$env:USERPROFILE\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe" --path . res://scenes/micro.tscn
```

```powershell
& "$env:USERPROFILE\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path . -s res://tools/test_aftermath.gd
```

Windowed route, with pictures: `-s res://tools/capture_refinement.gd -- --only=convoy|won|lost|village|words --out=<folder>`.

## Pictures

![Ambush](01-ambush-before-after.jpg)
![Open battle](02-open-before-after.jpg)
![Places to wait](03-convoy-places.jpg)
![Lying in wait](04-lying-in-wait.jpg)
![End of a battle](05-end-before-after.jpg)
![Pursuit](06-pursuit.jpg)
![Retreat](07-retreat.jpg)
![Village](08-village-before-after.jpg)
![Map](09-map-before-after.jpg)
![Encounter](10-card-before-after.jpg)
