# R10-B.1: the warfare laboratory in the campaign

Branch `feat/r10b-warfare-integration`, on top of `prototype/r10a-large-scale-warfare`. Experimental: not for `develop` until a person
has played it. Everything below was checked by scripts; nobody has judged how it feels.

## Audit

The laboratory (`experiments/godot-sentinel-warfare-r10`) began as a copy of this game's battle, so the two had the same files with two
histories. What was compared, and what was done with it:

| Part | Laboratory | Campaign | Decision |
|---|---|---|---|
| `hybrid_sim.gd` | places, lines, charges, target search for 500 | identities, equipment, missions, villages, forts | one file: the campaign's, with the laboratory's stages put in |
| `nav_2d.gd` | shared paths, budget per step | older | laboratory's |
| `hybrid_renderer.gd`, `map_renderer.gd`, `vau_art.gd` | batched figures, steady Viriato | older | laboratory's drawing, campaign's art |
| `deployment.gd` | blocks of 20 to 60 men | the company's bands, palisades, fort gates | both: see "Small bands" |
| `battlefield_generator.gd` | sizes up to 500 | terrain from the campaign map | campaign's, with larger sizes in `fields.json` |
| `hybrid_campaign_adapter.gd`, `encounters.gd` | not in the laboratory | owns request and result | kept; ids of allies and Romans made unique |
| `hybrid_main.gd`, `hybrid_hud.gd` | free-play scenarios, line drawing, ready orders | campaign card, missions, report | campaign's |
| save format | none | v1 | unchanged by this branch |

There is one battle simulation in the campaign, not two, and no temporary adapter. The laboratory keeps its own copy as a laboratory; the
next change to fighting should be made here and not there.

## Stages

1. Everybody on the field has an id of his own. 2. Target search by grid. 3. Shared paths. 4. Batched drawing (`9a02625`).
5. Formations with places. 6. Deployment of blocks. 7. Roman and Lusitanian doctrine, `data/doctrine.json`. 8. Cavalry (`31cfdcc`).
9. Requests, ground and results up to 500 (`128e099`). 10. Deployment survey back to its old cost (`8450f4e`).

Stages 1 to 4 and 5 to 8 were committed in two groups because they edit the same functions. Stage 1 by itself does not pass the whole
regression; the branch's head is what was tested.

## Small bands

The first complete version lost battles that the campaign had been balanced around: "Hold the Neck" went from 4 won out of 4 to none.
Rules meant for blocks of forty were being applied to bands of six. Since then `HybridSim.SMALL_BAND` (10) divides them: a band of up
to ten men keeps the campaign's spacing, turning, courage and cohesion, and a larger one uses the laboratory's. No test was changed.

## What is different for the player

- Romans are clearly better in open ground with equal numbers, by formation and not by a bonus: 200 people, lost; 300 people, 93
  Romans standing against 6 of ours after two minutes in one seed, won by us in another, 99 against 3 in a third.
- Irregular ground takes that away: the same 300 in woodland were won by us.
- "Hold the Neck" is harder: still won in 4 seeds out of 4, in 107 to 161 s (71 to 99 before), with 12 to 16 of ours alive (15 to 23).
- The cavalry mission resolves in 14 of 14 seeds that start it (17 of 18 before).
- Encounters keep their size. Nothing in this branch makes patrols larger; a large battle needs large forces in the campaign.

## Results

`Encounters.validate` and `apply` are the same functions as before. `tools/test_large_battle.gd` fights 30 to 500 people through the real
request, ground and result: each person once on the field and once in the result, one change to the world, the same when told twice.

## Not in the campaign yet

- Drawing a line with the mouse and the four ready orders of the laboratory. The deployment screen has the campaign's own controls.
- Cavalry outside the existing controlled mission. No horses in the economy, no free horses. Its artwork is provisional.
- Javelins for everybody: a man has them when the company has handed them to him.
- The laboratory's stand-in art for Oxthraca and the Roman camp; the campaign has the real one.

## R7

Nothing here reads the size of the world or the number of places. Ground comes from the request (`site.patch`), allies from the
request's list, any length. R7-A and R7-B.1 are not merged here. Files both would touch: `encounters.gd` (this branch does not) and
`fields.json`.

## Speed

GTX 1060, 1600×900, no vsync, one window at a time and nothing else running. `tools/capture_large_battle.gd`, real time, bands sent forward
by a script. Against develop (`713cb03`), first 25 s:

| | develop | here |
|---|---|---|
| 50, open | 153 fps, 99% 11.8 ms | 165 fps, 99% 10.6 ms |
| 100, woodland | 53 fps, 99% 32.1 ms | 77 fps, 99% 18.6 ms |
| 150, open | 39 fps, 99% 51.6 ms | 86 fps, 99% 18.7 ms |

Here only, first 45 s:

| | fps | median | 95% | 99% | loading |
|---|---|---|---|---|---|
| 100, woodland | 58 | 15.6 ms | 34.0 | 57.2 | 0.6 s |
| 200, open | 64 | 15.4 ms | 22.6 | 28.6 | 0.7 s |
| 200, rocky, rain | 53 | 18.2 ms | 27.3 | 29.8 | 0.7 s |
| 300, open | 43 | 21.6 ms | 33.2 | 41.8 | 0.9 s |
| 300, woodland, night | 42 | 23.1 ms | 30.8 | 33.1 | 0.9 s |
| 500, open | 30 | 32.3 ms | 48.8 | 55.3 | 1.2 s |

500 is experimental: playable at 30 fps on this machine and no better. Woodland at 100 gets slower after the first half minute; not looked
into. Retreat, aftermath and the campaign map were not measured apart.

Pictures in `docs/r10b-warfare/`, all from the running game. The cavalry's art is provisional.

## Checks

- Full regression of 59 suites on the integrated code: 56 clean. Of the other three, `test_deployment` (its time limit, since fixed in
  `8450f4e`) and `run_tests` (2.26 ms for a limit of 2, with five other suites running) pass when run alone on the final code.
- **One known failure:** `test_campaign_missions` expects at least one dead in the convoy raid of seed 151, chosen because it used to
  cost a man. That seed now costs two wounded. Over seeds 149 to 158 every raid is won in both versions, with 4 dead and 11 wounded
  before and 2 dead and 14 wounded now. The test was left alone: whether to choose another seed is the maintainer's decision.
- Windowed journeys from the campaign and back, pressed where the buttons stand: village won, lost, given up; fort won, left; allies;
  saved and loaded in the middle; Viriato down; wounded, garrison, attacked village, every window; deployment with a palisade; resistance.

## Play it

```powershell
& "C:\Users\joseb\sentinel-r10b\experiments\godot-sentinel-2d\Play-Campaign-Isolated.bat"
```

It opens the campaign of the folder it stands in, and keeps its saves apart (`%USERPROFILE%\sentinel-saves\sentinel-r10b`), so the saves
of other versions are neither read nor overwritten.
