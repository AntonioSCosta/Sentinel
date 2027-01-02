# SENTINEL R10-A: Warfare Lab

A separate Godot project for battles of up to 500 people. **The campaign and the production battle engine are not touched**: this folder has its own copy of the engine, and nothing in `experiments/godot-sentinel-2d/` changes.

![An army forming up](docs/evidence/03-drawing-the-line.jpg)

## Play it

Windows, Godot 4.7.2. From this folder:

```
Play-Warfare-Lab.bat
```

It looks for Godot in `%USERPROFILE%\tools\godot-4.7.2\`; set `GODOT_BIN` if yours is elsewhere. Or open `project.godot` in Godot and press F5. The menu has an English and a Portuguese button.

| Battle | People | What to try |
|---|---|---|
| Small infantry fight | 25, 50 | Today's size |
| Infantry battle | 100, 150 | Several bands a side |
| Large open field | 200, 300 | A Roman line at its best: go round it |
| Battle in the woods | 100, 200 | The same line pulled apart by trees |
| Cavalry encounter | 60, 120 | Horse on both wings |
| Forming up | 150, 300 | The Romans wait; try the formations |
| Stress test | 500 | Everybody fights. 34 to 55 frames a second on a GTX 1060 |

**Forming up.** Drag with the right button: the line you draw is where the army stands, and each man's place is shown while you draw. It faces the enemy by itself (Ctrl for the other way). Each band shows how wide and how deep it would stand, and only those that do not fit turn red. A double click takes every band of a kind. Four ready dispositions, three formations, width with + and -, Q and E to turn. Enter begins.

**In battle.** Click, box or 1–9 to choose bands, Ctrl+A for all. Right click to go or attack, right drag for a line, C attack nearest, V hold, Z follow Viriato, R retreat, Tab formation, Space pause. WASD and the wheel move the view.

**As Viriato.** B. WASD, Shift to run, left button strikes, right blocks, F throws, Ctrl dodges. B again gives the army back.

At the end there is a roll of **everybody by number**: what became of him, whom he killed, his wounds and his horse. There are no stand-ins: every figure on the field is a man who can be ordered, hurt and killed.

## How fast it is

GTX 1060 6 GB, i7-6700, 1600×900 in a window, no vsync, Godot 4.7.2 editor build, open field, one window at a time. Frames a second, and in brackets the slowest 5 % of frames in ms.

| People | Apart | Marching | Melee | Retreat | Afterwards | Melee **before** | Ran at, before |
|---|---|---|---|---|---|---|---|
| 25 | 353 (3.9) | 275 (5.7) | 296 (5.2) | 336 (4.2) | 400 (3.0) | 280 (5.1) | 100 % |
| 50 | 285 (5.1) | 242 (6.2) | 212 (8.0) | 222 (7.1) | 289 (4.1) | 189 (8.3) | 100 % |
| 100 | 164 (9.3) | 135 (11.4) | 93 (19.0) | 143 (12.0) | 222 (6.9) | 107 (14.7) | 100 % |
| 150 | 128 (14.1) | 112 (16.2) | 104 (13.7) | 126 (12.0) | 181 (6.8) | 46 (36.4) | 99 % |
| 200 | 110 (12.3) | 88 (16.0) | 78 (16.7) | 93 (14.4) | 108 (11.3) | 23 (79.3) | 96 % |
| 300 | 92 (13.6) | 72 (17.5) | 61 (19.2) | 77 (16.2) | 120 (9.2) | 9 (128.9) | 62 % |
| 500 | 55 (23.6) | 42 (30.1) | 34 (38.0) | 45 (29.5) | 78 (14.3) | 5 (251.4) | 32 % |

All of them now run in real time. Loading takes 0.25 to 0.7 s; memory is 68 to 91 MB (59 to 69 before). Melee includes slings and javelins in the air. "Afterwards" is the field of the fallen with the roll on the screen. Raw output: [before](docs/measured/bench-before.txt), [after](docs/measured/bench-after.txt).

**R10-A.5** costs 2 to 7 % of that. The table above is from the day before; on the day of R10-A.5 the same computer was slower, so both versions were measured again in turns, twice each (frames a second in the melee; [raw](docs/measured/bench-r10a5.txt)):

| People | R10-A, same day | R10-A.5 |
|---|---|---|
| 300 | 53, 53 | 50, 52 |
| 500 | 28, 28 | 26, 26 |

Once each, R10-A.5 only, same day: 50 people 192, 100: 87, 150: 96, 200: 71, woods with 200: 53, cavalry with 120: 74. The owner's own lab window was open during all of these.

**At 100 people the melee is a little slower than before** (93 against 107): up to 130 people everybody still thinks on every step, and the new rules cost something. It stays above 60 on average, with some frames of 19 ms. Letting men take turns from 80 people would fix it; it was not done because it changes how battles of that size play out.

| Other fields | Apart | Marching | Melee | Retreat | Afterwards |
|---|---|---|---|---|---|
| Woods, 100 | 133 (10.3) | 107 (12.8) | 89 (15.7) | 112 (13.6) | 184 (6.3) |
| Woods, 200 | 83 (14.4) | 66 (17.8) | 61 (19.0) | 78 (15.6) | 105 (10.6) |
| Cavalry, 120 | 156 (10.4) | 112 (14.2) | 91 (15.9) | 125 (13.3) | 220 (5.2) |

**Largest army shown to be playable: 300 people.** It keeps 61 frames a second in the melee. 500 runs in real time at 34; it is a stress test, not a recommendation. What holds 500 back: each step of the simulation takes 9 ms and has to run about twice a frame at that speed, and moving the figures takes 7 ms more. Both are GDScript, so the next gain would come from an exported build (not measured) or from native code.

Above 130 people the engine lets men think in turns (every 2nd, 3rd or 4th step), and the figures glide in between. Results are the same for the same seed and orders, with one processor core or several.

## Viriato trembled (R10-A.5)

In battles above 130 people everybody takes turns at being moved, and whoever draws them fills in the way. Viriato in the player's hand never waits for a turn, but was filled in like the others: he jumped ahead and back several times a second, and the camera, one frame late, doubled it. Now he is drawn between his last two places and the camera follows that.

Shake on the screen in px, and how many frames he was drawn going backwards (`tools/test_motion.gd`, which records where he is, where he is drawn and where the camera is):

| People | Walking | Running | In the press | Frames back, walking |
|---|---|---|---|---|
| 100 | 2.9 → 0.02 | | | 0 now |
| 300 | 7.7 → 0.04 | | | 52 of 174 → 0 |
| 500 | 12.3 → 0.12 | 16.6 → 0.17 | 12.9 → 0.12 | 0 now |

From key to movement: 32 ms at 100 people, 33 at 300, 59 at 500. Nothing is smoothed.

## What was wrong, and is not any more

All seven findings of the [audit](docs/engine-audit.md) were reproduced with the engine running before anything was changed ([before](docs/measured/audit-before.txt), [after](docs/measured/audit-after-a1.txt)).

| Finding | Before | Now |
|---|---|---|
| Men sharing a number with an enemy, 200 / 300 / 500 people | 1 / 51 / 151 | 0 |
| Everybody looking for an enemy once, 500 people | 49.8 ms | 0.36 ms |
| Order to retreat, 500 people among rocks | 840 ms | 2.2 ms |
| A line of 80 men | 10 abreast, whatever was asked | as wide as asked, 20 by default |
| A death in a large band | counted once for each man who saw it, so bands of 40 broke after a few dead | weighs by the share of the band he was |
| Legionaries | threw nothing | two pila |
| Horse and rider | one body | two |

## Read more

- [Why a Roman line wins in the open, and how it is beaten](docs/asymmetry.md), with sources
- [Horse, its temporary artwork and what has to be drawn](docs/cavalry.md)
- Pictures of all of it: [docs/evidence](docs/evidence)
- [From this lab to the campaign](docs/campaign-integration.md): a specification, nothing built

## Known limits

- **Nobody but Claude has played it.** Automated play with real clicks and keys is not a human's opinion of whether it is fun, clear or fair.
- In a long melee lines still dissolve into a crowd, less than before. The places are kept while men march and wait, not in the press.
- From far away men are small, and the two sides are told apart by colour more than by outline.
- On the largest fields the view can go past the edge of the map and show black.
- At 250 a side an attack from the sides does not yet beat a Roman line, it only makes it even ([results](docs/asymmetry.md)).
- The Lusitanian horseman is a tinted Roman one, and neither rider has a readable face: the drawing lacks it. [What to draw](docs/cavalry-assets.md).
- Fields are generated; there are no buildings, rivers or camps here.
- There is no saving, and nothing goes back to a campaign.

## Decided without the owner

- Every number in `data/doctrine.json`, and that Lusitanian warriors now carry javelins.
- That the old faction-wide differences are gone from this copy.
- Men fighting in turns above 130 people, to keep real time.
- Horse that rides clear by itself after a few seconds of melee.
- The line drawn with the right button always faces the enemy.
- 50 men as the largest band, and the sizes offered in the menu.
- R10-A.5: Roman infantry in blocks of at least 16, horses that die more easily, and the rules in [asymmetry.md](docs/asymmetry.md).

## Tests

```
godot --headless --path . --import
godot --headless --path . -s res://tools/test_scale.gd -- --part=identity     (also open, woodland, rocky, battle)
godot --headless --path . -s res://tools/test_formation.gd
godot --headless --path . -s res://tools/test_doctrine.gd                     (rules; --on=open|woodland|rocky|flank for battles)
godot --headless --path . -s res://tools/test_cavalry.gd
godot --headless --path . -s res://tools/test_motion.gd -- --men=500         (also 100, 300: nobody trembles)
godot --path . --audio-driver Dummy -s res://tools/play_lab.gd                (needs a window: plays the lab with clicks and keys)
godot --path . --disable-vsync -s res://tools/bench.gd -- --men=300
```
