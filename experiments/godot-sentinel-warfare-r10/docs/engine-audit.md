# R10-A: audit of the battle engine

> Superseded by measurements: every finding below was later reproduced with the engine running and fixed in the lab's copy. See the [README](../README.md).

Read from `develop` at `311296d`. The battle code (`scripts/hybrid`, `scripts/sim`) is identical in PR #93 (`7b5af82`), so this holds for both.
Line numbers are of `experiments/godot-sentinel-2d/scripts/hybrid/hybrid_sim.gd` unless another file is named.

**How to read it.** *Measured* means an earlier milestone measured it on the owner's computer. *Counted* means operations worked out from the loops. *Proposed* means not built. **No time in milliseconds was measured for this document**: Godot was not available.

## Where the engine stands

Measured in R5C (`docs/r5c-battle-command/README.md`), GTX 1060, 1600×900, open ground / woodland:

| People | Frames a second |
|---|---|
| 100 | 76 / 65 |
| 120 | 65 / 59 |
| 150 | 53 / 49 |

At 120 in woodland the simulation took 9 of the 17 ms; the rest was drawing. Nothing above 150 has been measured on this engine. R5E to R9-A came after those figures, so they must be measured again first.

## What grows with the square of the men

Counted, distance checks, everybody alive and split evenly:

| Loop | Runs | 150 | 300 | 500 |
|---|---|---|---|---|
| `_pick_duel_target` (3330), men **without a target** | every step | 11,250 a step | 45,000 | 125,000 |
| `_men_tick` (2479), support and foes near | 3 steps in 9 | 7,500 a call | 30,000 | 83,333 |
| `_update_terrain_flags` (1844), upper bound | 1 step in 9 | 11,250 a call | 45,000 | 125,000 |

1. **The quiet line is the expensive one.** At 3157 a man who has a foe looks for a better one every 8 or 16 steps. A man who has none fails `keep` and searches the whole enemy side on **every** step, 60 times a second. Two armies facing each other out of reach pay the full price for nothing.
2. **A rout is a spike.** When a Roman band breaks, `_squad_tick` calls `_trigger_fighter_panic` (2425) for every man in the same step. Each call asks for a path of his own and goes over all fighters. A path that is not a straight line allocates three arrays the size of the map and uses a heap of small arrays (`nav_2d.gd`, `find_path`), with no cache.
3. **Every missile in the air** checks the whole enemy side on every step (3918).
4. **Bands repeat work.** `alive_members()` builds a new array for each band on each step; `centroid()` is worked out again at each call.

Separation is *not* a problem: `_find_neighbours` (3359) already uses a grid. The same grid can answer 1, 3 and most of `_men_tick`.

**When it cannot keep up** it slows down instead of failing: `hybrid_main.gd` (1048) runs at most four steps a frame. But four late steps make that frame four times as long.

**Drawing.** Each man is a `Node2D` and a `Sprite2D` with a `ShaderMaterial` of his own (`hybrid_renderer.gd`, 169), and the fallen keep theirs. Separate materials are likely to prevent batching; that must be measured in a window.

**An earlier answer exists, for another engine.** `perf/sentinel-2d-large-battles` (Antigravity, not merged) took the older `BattleSim2D` from 5 to 77 frames a second at 300 people, by its own figures. Its grid, path cache and ordered drawing are worth reusing. Its numbers say nothing about `HybridSim`.

## What breaks before speed does

1. **Two men with one number, from 100 Lusitanians up.** `_spawn_from_encounter` numbers Viriato 1, the other Lusitanians from 2 and Romans from 100. The 99th companion gets 100, the first Roman's number. The renderer keeps figures by number (`_nodes[f.id]`), so one overwrites the other: a figure is left standing and two men share one sprite. The burning ball's list of men already hit (1822) has the same fault.
   Not visible today: the 150-person benchmark has 60 Lusitanians. **Any battle of 100 a side hits it.** Results use `warrior_id`, not this number, so campaign casualties are not affected.
2. **The fields are too small.** The largest generated field is 102×62 tiles (1632×992 px), for any number above 100 (`fields.json`).
3. **A line is at most ten men wide** (`files_of`, 4168). A hundred men stand ten deep at 28 px a rank. A sword reaches 29 px, so most of them never fight.
4. **Five bands can be chosen**, by keys 1 to 5. At 250 a side that is fifty men a band, with nothing above the band to command.

## Romans in the open: what is there

- Both sides get the same cohesion: up to 0.60 from neighbours, 0.30 for a line, 0.15 for holding (`_men_tick`). Discipline is not Roman yet.
- A legionary has slightly better odds with the shield (0.48 against 0.40 and 0.43) and 2 % more damage, and is slower (44 against 58).
- Legionaries keep their place in the rank and step forward together (`_roman_line_orders`), but **throw nothing** (`_throws`) and nobody relieves a tired front rank.

Proposed, as rules the player can see and answer, not as bonus damage:

| Rule | Roman strength | The answer |
|---|---|---|
| Cohesion of the unit | A formed cohort loses heart slowly and closes its gaps | Break the form: slope, wood, flank, rear |
| Volley of pila before contact | Costs the enemy shields and order | Loose order, or make them throw early |
| Relief of the front rank | Fresh men in front in a long fight | Do not fight the long fight |
| Slow to turn | – | Two directions at once |

Acceptance: equal numbers on open ground, frontal, many seeds: Romans win clearly. The same forces with a slope, a wood or a flank: they do not.

## Cavalry: what is there

Roman horse already works, in pairs, in one scenario (`o-vau-equites`): flanking, a charge that needs a run, rough ground and stakes that ruin it, and a braced spear line that throws it back.

Missing for a vertical slice:

- **No Lusitanian horse** and no order for the player to give one.
- **A charge strikes one man** (×1.55), with no mass: a rider takes the room of a man on foot.
- After the blow he stands and duels. Nothing makes him ride out and come again.
- Horse and rider are one body: nobody is unhorsed.

Proposed slice: one Lusitanian and one Roman squadron of 12 to 20; charge, ride through or recoil, withdraw, form again; the horse can fall and leave the man on foot, with his name and his fate kept.

## Placing the army

`deployment.gd` (R5E) already has the allowed ground, the reasons for refusal, dragging, turning and paid works. What does not scale is placing bands one by one.

Proposed: draw the front with one drag; the bands share it in order (centre, wings, reserve, horse); three ready-made plans to start from; then adjust any band as today.

## What must fit later

- **R9-A:** men of a village or a warband are counted by band key, 4 and 5 (`hybrid_campaign_adapter.gd`, 28), and one allied warband may join a battle. More allies need a list, not keys. Each man needs an owner.
- **R7:** ground comes from the request's patch of terrain. A larger field needs a larger patch, not a new source.
- **Campaign:** `warrior_id` and `roman_group_id` stay with every man, so that a death in a battle of 500 is still somebody's.

## Order of work

Each step ends with something run and measured.

1. Import the project and run `perf_battle.gd` again at 25 to 150: today's figures.
2. Stand-alone project here, with a **copy** of the engine, never an edit of the original. Unique numbers, a wide field, wide lines. Measure 100, 200, 300, 500.
3. Searches through the grid, and men without a foe looking in turns; path cache and a shared way out for a rout; band totals once a step. Measure after each.
4. Drawing, only if the window says it is the limit.
5. Roman rules, against the acceptance above.
6. Cavalry slice.
7. Placing the army.

Every man counted as a combatant must have a position, health, a target and a fate. If 500 does not hold 60 frames a second, the document will say what number does.
