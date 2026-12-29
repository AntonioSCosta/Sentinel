# SENTINEL: The Promise (R8-A.3 prologue prototype)

A playable, stand-alone prototype of the game's opening: Galba's betrayal of the Lusitanians, 150 BC, and the three winters that lead to the campaign.
About 7 to 13 minutes at reading pace (estimated by a scripted player), in five short chapters. It is a separate Godot project. It touches neither the campaign nor its saves.

**Status: a consolidated prototype, not approved as the opening of the game.** The first human playtest (R8-A) gave it **2.2 of 5**. The owner then played R8-A.2, found it noticeably better, and asked for steadier and sharper sentries and for more room at night. R8-A.3 does that, and **no person has played R8-A.3 yet**. All checks below are automated.

![The betrayal](docs/shots/13-betrayal.jpg)

## Play it

Godot 4.7.2. From the repository root (the first command is needed once, and again after an update):

```
godot --headless --path experiments/godot-sentinel-prologue --import
godot --path experiments/godot-sentinel-prologue
```

WASD or arrows to walk, Shift to run, **E to speak or take, held down for what takes time** (lifting somebody, untying a rope), **F, J or the left mouse button to strike**, 1 to 3 or arrows and E to answer, Esc to
pause. It saves by itself. *Go back a little* in the pause menu returns to the start of the present objective. Saves of R8-A are set aside.

## R8-A.3: the night

![Sentries before and after](docs/shots/compare/sentries.gif)

| Asked | What was wrong | Now |
|---|---|---|
| Two sentries shake | All three patrols of the wood were stuck. When something stood in the way they asked for a new path at every step, and every new path began at the corner they had just left: one step forward, one back, up to 2,049 turns in 40 s | The way is looked up once and walked. Every sentry reaches every point of his round. Test: no quick turns to and fro in ten situations |
| Sentries notice too little | They saw 5 m ahead, only the player, and through trees. Stuck, they also always faced the same way | They see 7 m, farther by firelight or when somebody runs, half as far from the corner of the eye, and hear steps behind them. Trunks and rock block the view. Those who follow you can give you away |
| Fair, understandable | A sentry chased you wherever you were for three seconds | He stops and looks, then walks over, then calls out and gives chase. He goes where he **last saw** you, looks about, and gives up. A faint fan shows where he looks; a bar shows his suspicion; a word says what he thinks |
| More room at night | One wood of 1200×700, one way through | 1720×1000, with a ridge in the middle: **over it**, short, two torches, or **round below it**, long, thickets, past the prisoners. 23 thickets to hide in. Those who follow come into the thicket with you |
| | The shelter had no other side | 1240×800, a second ford and 11 thickets. Put the fire out, **or show yourself at the stream and lead the torches away**. A fire left burning costs somebody |

## What the first playtest said, and what changed in R8-A.2

| Criticism | Change |
|---|---|
| Boring; too slow | 20 scenes instead of 26, 1,131 words of dialogue instead of 2,604; the errands (ewe, water, wood) are gone |
| Villagers stand still | 22 people and animals with daily rounds: they grind, haul, mend, tend, talk, sit, run, and stop for you. They pack and leave with you |
| Consequences unclear | Every answer changes who can be saved, how, or at what cost ([matrix](docs/narrative.md#consequence-matrix)). The last page names everybody and says what became of them |
| The betrayal is a game of tag | 28 civilians act for themselves; soldiers seize them in front of you. You can pull people out of their hands |
| Soldiers do not touch their victims | They take hold, drag down, strike, march on. Restrained: no blood, no close-ups |
| The ditch does not convince | Real relief: thrown earth, lips, sloped lit banks, a dark bottom with rain in it. What stops you is what you see |
| Wants to choose whom to save | Nine named people, found and brought out one by one. Nobody can reach them all in time by going for everyone |
| Survivors should go with Viriato, fight, die | They follow, slow you down, have wounds of their own; two or three can fight; they can be killed or taken, for good |
| Captives | A fire in the wood with prisoners, some of them yours. Watch, lure the guards off, untie them one by one, or walk by |
| Sound, atmosphere | Wind in the trees, crickets, a crowd, thunder, steps, blows; night rain, lightning. **Generated, and judged by nobody's ear yet** |

## Read

| | |
|---|---|
| [docs/history.md](docs/history.md) | Research with sources: what is told, uncertain, interpreted, invented, or only play |
| [docs/narrative.md](docs/narrative.md) | Outline, consequence matrix, the nine survivors |
| [docs/architecture.md](docs/architecture.md) | How it is built, what a campaign would receive, the R8 plan |
| [docs/shots/](docs/shots/) | Pictures from a real window, and [before and after](docs/shots/compare/) |

## Test results (29 December 2026, Windows 10, GTX 1060)

| Check | Command (`godot --headless --path . -s ...`) | Result |
|---|---|---|
| Story: files, 400 random players against random soldiers, choices that matter, wounds, death, the night, the handoff, saves, broken files, languages | `res://tools/test_story.gd` | 876 checks, 0 failed |
| People and soldiers in the real scene: daily rounds, flight, the ditch, following, fighting, death, prisoners, **sentries (steadiness, eyes, ears, memory), both ways through the wood with 0, 3 and 8 companions, three ways through the torches**, saving in the middle | `--fixed-fps 60 ... res://tools/test_danger.gd` (or `-- --part=village`, `plain`, `company`, `wood`, `sentries`, `routes`, `save`) | 135 checks, 0 failed |
| Everything on offer, and every stop of every round, can be walked to | `res://tools/test_ways.gd -- --from=0` (then 3) | 3,399 checks, 0 failed |
| First screen with missing files, a broken save, or a save of the first version | `res://tools/test_start.gd` | pass |
| Each person on the plain can be brought out, in three seating arrangements | `res://tools/play.gd -- --each=apano,sunua` (and the others) | 21 of 21 |
| Title to end by key presses, three ways (below), and once struck down on purpose | `res://tools/play.gd -- --style=alone` / `some` / `all`, `--fall` | pass |

### Three journeys

Played by a script that presses keys. **These are checks, not playtests.** They say nothing about whether the story moves anyone or whether it is fair to a person.

| | Saves himself (`alone`) | The boy, and those who can fight (`some`) | Tries to reach everybody (`all`) |
|---|---|---|---|
| Alive and with him in 147 | Camira | Apano, Cumelius, Camira | Cumelius, Camira, Cilea, Doquirus, Talabus |
| Taken | Apano, Cumelius, Tritia, Cilea | Tritia, Cilea | Apano, Sunua, Tritia |
| Dead | Sunua, Tongius | Sunua, Tongius | Tongius |
| Elsewhere, or never met | Doquirus; Talabus | Doquirus; Talabus | |
| Would join the company | nobody | Cumelius | Cumelius, Talabus |
| Struck down | 0 times | 0 | 5 |
| Length at 180 words a minute | 6.9 min | 9.2 min | 12.5 min |

The same way of playing does not always save the same people: it depends on who is reached first. With sharper sentries fewer of the prisoners at the fire come away than in R8-A.2.

- `--fixed-fps 60` before `--path` makes the headless play fast; `--read=180` reads at 180 words a minute. `--shots=DIR` takes pictures; leave out `--headless`.
- In a window at 1600×900: a steady 60 frames a second, soldiers included (median 16.7 ms, 99% under 17.5 ms), the larger night maps included. The worst single frame, 0.14 s, is a map being built behind a black screen; with soldiers about it is 0.12 s, once.

## Known limitations

- **Nobody has played this version.** Whether it is moving, fair or clear is unknown.
- **Sound was checked only as numbers** (levels, clipping, loop seams), not by ear. No music, no voices.
- **Borrowed figures.** Nobody can be seen bound, carried or grieving; Apano and the children are small adults; the diggers use a woodcutter; the Roman officer has a drawn sword even while he smiles.
- Fighting is deliberately small: one blow, no blocking. It exists to pull people free, not to win.
- Companions do what they do: they cannot be given orders.
- Prisoners cannot be followed after that night; what became of them is one line.
- A sentry who is hit with the staff again and again cannot answer. It wins nothing, but it looks foolish.
- No gamepad, key remapping, volume or text-size settings. Holding E has no press-once alternative.
- English only. The structure takes other languages; no translation exists.
- History: several points are marked unverified in `docs/history.md`, among them five of the names, the shape of the houses, and the size of the ditch.

## Decided without the owner

All can be undone.

1. **The nine survivors**, their names, and who they become. Three could join the company; the others would not become warriors.
2. **The boy is never killed**, only taken. No other child is shown being hurt.
3. **Viriato cannot die**: when he falls, somebody who is with him is taken in his place.
4. **He can strike**, with a staff, or wound with a hidden knife. In R8-A he could not fight at all.
5. **Civilians are shown seized, struck down and lying still**, without blood. In R8-A the screen went dark instead.
6. **Not everybody can be saved** on one journey, and the game never says who was possible.
7. **The council still cannot be won**, Arantonius always dies, and it still ends in August 147 BC, handing over facts, never food, silver or gear.
8. Cut: the middle winter, the stranger, telling the children, and the errands.
9. **Seven sentries in the wood** instead of five, and the numbers of what they see and hear.
10. Working title *The Promise*. A separate project with copied art and three copied sounds.

## What is in `assets/`

Copied unchanged from `experiments/godot-sentinel-2d/assets` (R6B): the pixel art made for this project, `horn`, `clash`, `shield` and `sling.wav`, and the fonts Cinzel and EB Garamond (SIL Open Font License).
`grade.gdshader` had its include path changed; `ground.gdshader` is new. The other sounds are original, made by `tools/make_audio.py`.
