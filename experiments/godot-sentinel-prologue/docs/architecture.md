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
scripts/watch.gd     the soldiers who look for you
scripts/game.gd      keys, screens, sound, the save
```

The story is **one flat dictionary of facts**, plus data that reads and writes it.

- A **beat** has a chapter, a map, a sky, an objective, a `goal` (conditions), and a `next`. It may open with a card, a dialogue, a sound and effects.
- A **thing** is what E does, somewhere or to someone, `when` conditions hold: a dialogue, effects, or both.
- An **actor** has one row per situation; the first that holds is where they are.
- **Conditions**: `fact`, `!fact`, `fact=word`, `fact>=2`, `fact<2`. **Effects**: `fact`, `!fact`, `fact=word`, `fact+1`. That is the whole language.

There is no quest log, no scripting language, no branching tree and no editor. 26 beats in a line needed none of them. If a later
chapter needs two objectives at once, let `next` become a list before anything larger is built.

How it covers what was asked: chapters and objectives are beats; persistent characters are actors; scripted events are `enter`, `say` and `sound`;
historical milestones are dated cards; optional talk is a thing that no goal waits for.

**Checked when it loads** (`Story.check`): missing texts, names, maps and dialogues; goals and conditions waiting for a fact that nothing gives; a chain of beats
that breaks or loops. A broken file stops at a plain screen that names the problem.

**Languages.** Copy `data/text/en.json` to `pt.json` or `es.json` and translate the values. Missing lines stay in English. The language is the
system's, or `--lang=pt`. Sentences are whole, never glued from parts. Both fonts have the Portuguese and Spanish letters (tested).

## Integration contract (proposal)

At the end, the prologue writes an outcome (`Story.outcome()`). It is **facts, not amounts**: the campaign decides what they are worth, so
the prologue can never unbalance it. Nothing reads this file today.

```json
{"format": "sentinel.prologue.outcome", "version": 1, "date": "147 BC, August",
 "company": {"men": 13, "leader": "viriato", "known": [
   {"id": "cumelius", "origin": "fictional", "suggested_archetype": "fundeiro",
    "old_wound": "leg", "wound_healed_clean": true, "bonds": ["fed_in_hunger", "carried_from_the_plain"]}]},
 "followers": [{"id": "camira", "bonds": []}, {"id": "apano", "bonds": ["carried_from_the_plain"]}],
 "stores": {"grain": "a little"},
 "memory": {"voice": "caution", "vow": "remember", "share": "equal", "truth": "told", "door": "watch",
            "others_helped": 3, "answered_the_voice": true}}
```

| Area | What the campaign does now | What the outcome could do |
|---|---|---|
| Company | `WorldGen._company`: Viriato and 12 generated men | Replace **one** of the twelve, a slinger, by Cumelius. The number stays 13 |
| Equipment | `start_items` in `world_rules.json` | Nothing. R6C owns equipment |
| Food, silver | 15 and 20 | Nothing. The same start with or without the prologue |
| Wounds | Wounds heal and are gone | A trait or a line of biography; no wound carried in |
| Loyalty | 0–100 for each warrior; all twelve start alike | At most a small, capped start for Cumelius |
| Narrative state | None | An optional `prologue` field: `memory`, as given |

**Saves.** The field must be optional, and absent when the prologue is skipped. An older save simply has none, so nothing needs migrating. Determinism
holds if Cumelius replaces a man *after* the random draws, not before.

## The way into the campaign

The prologue ends in **August 147 BC**, with Vetilius at sea, thirteen in the hills, and Ribeira, Vau and Penedo named. That is the campaign's first
morning ("The praetor is on the sea", 15 August). Proposed: *New campaign* offers **Begin with the prologue** or **Begin the war**; the end screen opens
the campaign with the outcome; the existing opening text stays for those who skip, and is shortened for those who do not, who have just lived its first paragraph.

Two texts to reconcile. The campaign says "twelve men follow you"; the camp also holds Camira and Apano, who are not among the twelve. And the legacy web game has its own, different Galba
prologue; one of the two must become the canon.

## R8 production plan

| Step | Content | Needs |
|---|---|---|
| R8-B | People play it. Is it understood? Is it too slow? Is the flight fair? A Portuguese reader and a historian read the text | Owner's approval of direction and canon |
| R8-C | Move it into the main project as its own scene, using that project's art, text and settings classes. Drop the copies in `assets/` | R6B merged |
| R8-D | The menu choice, `prologue` as an optional campaign field, Cumelius in the company. Tests: old saves load, same seed gives same world | R8-C |
| R8-E | Missing figures: seated and huddled people, a child, a Roman without a drawn sword, a view over the valley. Music | Art direction, after R6C |
| R8-F | Portuguese and Spanish; larger text; remapped keys and gamepad | Final text |
| Later | Lines in the campaign that recall `memory` | R8-D |

Risks: a longer opening before the first battle (hence the skip); a second way of moving about beside the main game's (R8-C must choose one); and promising that choices matter if the campaign never recalls them.
