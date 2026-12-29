# SENTINEL: The Promise (R8-A prologue prototype)

A playable, stand-alone prototype of the game's opening: Galba's betrayal of the Lusitanians, 150 BC, and the three winters that lead to the campaign.
About 12 to 16 minutes at reading pace, in five short chapters. It is a separate Godot project. It touches neither the campaign nor its saves.

**Status: a prototype that no person has played yet, and that the owner has not approved.** All checks below are automated.

![The council](docs/shots/06-council.jpg)

## Play it

Godot 4.7.2. From the repository root (the first command is needed once):

```
godot --headless --path experiments/godot-sentinel-prologue --import
godot --path experiments/godot-sentinel-prologue
```

WASD or arrows to walk, Shift to run, E to speak or take, 1 to 3 or arrows and E to answer, Esc to pause. It saves by itself. *Go back a little* in the pause menu returns to
the start of the present objective. In the third chapter, stay out of the soldiers' sight; thickets hide you unless you run.

## Read

| | |
|---|---|
| [docs/history.md](docs/history.md) | Research with sources: what is told, uncertain, interpreted, invented |
| [docs/narrative.md](docs/narrative.md) | Outline, choices, characters |
| [docs/architecture.md](docs/architecture.md) | How it is built, the integration contract, the way into the campaign, the R8 plan |
| [docs/shots/](docs/shots/) | 25 pictures from a real window |

## Test results (29 December 2026, Windows 10, GTX 1060)

| Check | Command (`godot --headless --path . -s ...`) | Result |
|---|---|---|
| Story: files, rules, 300 random players through all five chapters, saves, broken files, languages | `res://tools/test_story.gd` | 8,379 checks, 0 failed |
| Everything on offer can be walked to, in 12 stories | `res://tools/test_ways.gd -- --from=0` (then 3, 6, 9) | 1,857 checks, 0 failed |
| First screen with missing files or a broken save | `res://tools/test_start.gd` | pass |
| Played by key presses, title to end, restart included: helping everybody | `res://tools/play.gd -- --style=kind` | pass, headless and in a window |
| The same, doing only what is needed, and getting caught once on purpose | `res://tools/play.gd -- --style=alone --catch` | pass |

- `--fixed-fps 60` before `--path` makes the headless play fast. `--read=200` reads at 200 words a minute: 12.4 minutes (alone, at 240) and 15.6 (kind).
- `--shots=DIR` takes the pictures; it needs a window, so leave out `--headless`.
- In a window at 1600×900: median 2.2 ms a frame, 99% under 3.7 ms. Building a map takes about 0.75 s, behind a black screen.
- The scripted player is a check, **not a playtest**. It says nothing about whether the story moves anyone, or whether the flight is fair.

## Known limitations

- **Placeholder figures.** The art has no poses for sitting by a fire, carrying a wounded man or grieving. Apano is a small adult. The Roman officer has a drawn sword even while he smiles.
- **The last look at the valley is told, not shown.** Fewer than twelve companions are on screen at the end.
- Soldiers notice Viriato, not those who follow him, and they see through trees.
- No music, no voices. Wind, rain, fire and water are generated loops, unheard by anyone so far. Sound was not checked by ear.
- No gamepad, key remapping, volume or text-size settings.
- English only. The structure takes other languages; no translation exists.
- History: several points are marked unverified in `docs/history.md`, among them the shape of the houses.

## Decided without the owner

All can be undone.

1. **Fictional village and companions**; no invented family for Viriato.
2. **No combat and no death by mistake.** Being caught sends you back a few steps and loses nothing; each time, the soldiers notice a little more slowly.
3. **The killing is never shown.** A horn, a dark screen, then rain.
4. **The council cannot be won.** The story says so plainly.
5. **Sunua cannot be saved**; three others and the man in the woods can be helped or not.
6. **It ends in August 147 BC**, where the campaign starts, and hands over facts, never food, silver or gear.
7. Working title *The Promise*.
8. Text about Galba's trial and about people sold into slavery is included, from the *Periochae*. Galba's own excuse is not.
9. A separate project with copied art, rather than code in the main one.

## What is in `assets/`

Copied unchanged from `experiments/godot-sentinel-2d/assets` (R6B): the pixel art made for this project, `horn.wav`, and the fonts Cinzel and EB Garamond (SIL Open Font License).
`grade.gdshader` had its include path changed; `ground.gdshader` is new. `wind`, `rain`, `fire`, `stream` and `alarm.wav` are original, made by `tools/make_audio.py`.
