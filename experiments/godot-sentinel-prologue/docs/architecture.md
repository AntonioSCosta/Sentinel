# Narrative architecture, integration contract and R8 plan

## The shape of it

```
data/story.json      beats, things one can do, who stands where, soldiers' rounds
data/dialogue.json   who says which line, on what condition; the answers
data/maps.json       ground, props, crossings, thickets
data/text/en.json    every word the player reads
        |
scripts/story.gd     facts and rules. No nodes, no clock, no chance        <- the only authority
        |
scripts/world.gd     draws a map, moves people, says where one can walk
scripts/danger.gd    what soldiers do to people, and what people do about it: civilians, companions, blows, prisoners
scripts/person.gd    one figure: walks, works, carries, sits, limps, falls
scripts/game.gd      keys, screens, sound, the save
```

The story is **one flat dictionary of facts**, plus data that reads and writes it.

- A **beat** has a chapter, a map, a sky, an objective, a `goal` (conditions), and a `next`. It may open with a card, a dialogue, a sound and effects.
- A **thing** is what E does, somewhere or to someone, `when` conditions hold: a dialogue, effects, or both.
- An **actor** has one row per situation; the first that holds is where they are.
- A thing may take time (`hold`), stand for each of several people (`each`, with `*` for the person), or happen by itself (`auto`).
- A **round** (`do` in an actor's row) is a list of stops: where, doing what, for how long, carrying what. Nobody walks at random.
- **Conditions**: `fact`, `!fact`, `fact=word`, `fact>=2`, `fact<2`. **Effects**: `fact`, `!fact`, `fact=word`, `fact+1`, and five rules by name (`@plain`, `@care`, `@treat.ID`, `@night`, `@years`), written once in `story.gd`. That is the whole language.

There is no quest log, no scripting language, no branching tree and no editor. 20 beats in a line needed none of them. If a later
chapter needs two objectives at once, let `next` become a list before anything larger is built.

How it covers what was asked: chapters and objectives are beats; persistent characters are actors; scripted events are `enter`, `say` and `sound`;
historical milestones are dated cards; optional talk is a thing that no goal waits for.

**People who can be lost** are facts too: `ID` is `with`, `taken`, `dead`, `fled` or `late`; `hp.ID` is their strength. There is one record of each person, so nobody can be in two states, be recruited twice
or come back. `danger.gd` moves bodies and writes those facts; it decides nothing about the story. The end of a beat never waits for an optional person.

**Fighting.** No code of the main game's battle is used: it is built for ordered squads on its own maps. What is shared is its figures, its sounds and its rhythm of
wind-up, blow and recovery. This is a means of protecting somebody for a moment, about 650 lines including the civilians, and it should be thrown away rather than grown if the prologue moves
into the main project (R8-C).

**Sentries** (the wood and the torches) have one record each: suspicion, the place where they last saw somebody, and how long they go on. Four states: on his round,
stopped and looking (from 0.35 until it falls to 0.1, so he cannot waver), searching a place, giving chase. `Danger.sees()` is one pure function of distance, angle, light, gait, thicket and
what stands between; every number is a constant at the top of the file. They act on `last`, never on where the player is. The way to a place is looked up once
(`_go`); that lookup at every step was the cause of the shaking.

**The ditch** is one list of points per stretch in `maps.json`. The picture (a height the shader looks at from the south: bank, lip, slope, bottom) and what stops
people are computed from the same points, and both run out towards the unfinished ends.

**Checked when it loads** (`Story.check`): missing texts, names, maps and dialogues; goals and conditions waiting for a fact that nothing gives; a chain of beats
that breaks or loops. A broken file stops at a plain screen that names the problem.

**Languages.** Copy `data/text/en.json` to `pt.json` or `es.json` and translate the values. Missing lines stay in English. The language is the
system's, or `--lang=pt`. Sentences are whole, never glued from parts. Both fonts have the Portuguese and Spanish letters (tested).

## Integration contract (proposal)

At the end, the prologue writes an outcome (`Story.outcome()`). It is **facts, not amounts**: the campaign decides what they are worth, so
the prologue can never unbalance it. Nothing reads this file today.

```json
{"format": "sentinel.prologue.outcome", "version": 2, "from": "150 BC", "date": "147 BC, August", "historical": ["viriato"],
 "viriato": {"old_wound": false, "times_struck_down": 1},
 "people": [
   {"id": "cumelius", "name": "Cumelius", "origin": "fictional", "fate": "alive", "skill": "sling", "old_wound": true,
    "bonds": ["fed_in_hunger", "brought_from_the_plain"], "in_147": "warrior"},
   {"id": "tritia", "name": "Tritia", "origin": "fictional", "fate": "taken_captive", "skill": "none", "old_wound": false, "bonds": ["not_reached"], "in_147": ""}],
 "equipment": ["knife", "sling", "falcata"],
 "stores": {"ate_well": true, "note": "The campaign's own opening amounts stand. The prologue gives no numbers."},
 "strangers_who_got_out": 5, "strangers_untied": false,
 "decisions": {"grain": "cumelius", "voice": "caution", "knife": "hidden", "fire": "small", "share": "enough", "vow": "remember"},
 "flags": {"sisters_together": false, "boy_and_grandmother": false, "captives_seen": true, "captives_left": true, "heard_of_rome": true}}
```

`people` always has all nine. `fate`: `alive`, `alive_elsewhere`, `taken_captive`, `dead`, `never_met`. `in_147`: `warrior`, `healer`, `community`, `messenger`, `contact`, or empty.
Wounds have had three years to heal: they arrive as a mark, never as lost strength.

| Area | What the campaign does now | What the outcome could do |
|---|---|---|
| Company | `WorldGen._company`: Viriato and 12 generated men | Each `warrior` alive (at most three: slinger, axe, spear) **replaces** one of the twelve. The number stays 13, also when nobody lived |
| Villages | Ribeira, Vau, Penedo | `healer`, `community`, `messenger` and `contact` are people to meet, not units |
| The taken | Nothing | A later campaign may bring one back. The prologue promises nothing |
| Equipment | `start_items` in `world_rules.json` | Nothing. R6C owns equipment |
| Food, silver | 15 and 20 | Nothing. The same start with or without the prologue |
| Wounds | Wounds heal and are gone | A trait or a line of biography |
| Loyalty | 0 to 100 for each warrior; all twelve start alike | At most a small, capped start, from `bonds` |
| Narrative state | None | An optional `prologue` field: `decisions` and `flags`, as given |

**Saves.** The field must be optional, and absent when the prologue is skipped. An older save simply has none, so nothing needs migrating. The prologue's own saves are now version 2;
version 1 saves of the prototype are set aside, not converted. Determinism
holds if they replace men *after* the random draws, not before.

## The way into the campaign

The prologue ends in **August 147 BC**, with Vetilius at sea, the camp in the hills, and Ribeira, Vau and Penedo named. That is the campaign's first
morning ("The praetor is on the sea", 15 August). Proposed: *New campaign* offers **Begin with the prologue** or **Begin the war**; the end screen opens
the campaign with the outcome; the existing opening text stays for those who skip, and is shortened for those who do not, who have just lived its first paragraph.

Two texts to reconcile. The campaign says "twelve men follow you"; the camp also holds people who are not among the twelve. And the legacy web game has its own, different Galba
prologue; one of the two must become the canon.

## R8 production plan

| Step | Content | Needs |
|---|---|---|
| R8-A.2 (this) | A living village, a betrayal people act in, survivors who can be saved and lost | The first playtest: 2.2 of 5 |
| R8-B | **A new human playtest.** Is it understood without text? Is it fair? Does losing someone hurt? A Portuguese reader and a historian read the text | Owner's approval of direction and canon |
| R8-C | Move it into the main project as its own scene, using that project's art, text and settings classes. Drop the copies in `assets/` | R6B merged |
| R8-D | The menu choice, `prologue` as an optional campaign field, up to three survivors in the company. Tests: old saves load, same seed gives same world | R8-C |
| R8-E | Missing figures: bound or carried people, a grieving pose, a child, a digging soldier, a Roman without a drawn sword, a view over the valley. Music | Art direction, after R6C |
| R8-F | Portuguese and Spanish; larger text; remapped keys and gamepad | Final text |
| Later | Lines in the campaign that recall `decisions` and `flags` | R8-D |

Risks: a longer opening before the first battle (hence the skip); a second way of moving about beside the main game's (R8-C must choose one); and promising that choices matter if the campaign never recalls them.
