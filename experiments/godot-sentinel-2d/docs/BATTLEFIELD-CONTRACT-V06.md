# Battlefield selection and multi-scenario combat — integration contract (V0.6)

Status: **contract and campaign side in place; no battle provider reads it yet.** Every encounter is still fought on
O Vau. This document says what the campaign now sends, and what a multi-scenario battle provider (Antigravity's
`experiment/sentinel-hybrid-multiscenario`, `6e9e334`) must do before a map in the registry may become `playable`.

## What the campaign sends

`sentinel.encounter.request` v1 gains one optional, additive field (the version stays 1):

```json
"battlefield": {"id": "o_vau", "scenario": "", "wanted": "mountain_pass"}
```

- `id`: the map to fight on. Always a `playable` entry; `o_vau` (the built-in map, `scenario` empty) by default.
- `scenario`: `res://` path of a `sentinel.godot2d.scenario/1` file for an imported map; empty for O Vau.
- `wanted`: the first `pending` map that matched, so the gap is visible in requests, saves and tests. Empty when none.
- Absent (requests frozen before V0.6, old saves): treat as O Vau.

Selection is `Encounters.battlefield(ctx, type, terrain, site)`: pure, no random draws, so a seed replays to the same
request. Inputs: the encounter type (`emboscada`, `assalto-coluna`, `defesa-aldeia`, `campo-aberto`), the terrain of the
company's cell, and a place within 2 km of the company. The registry is data, `world_rules.battlefields`:

| id | status | scenario | matches |
|---|---|---|---|
| `oxthraca_ruins` | pending | `data/scenarios/oxthraca-ruins.json` | any fight within 2 km of Oxthraca |
| `mountain_pass` | pending | `data/scenarios/mountain-pass-ambush.json` | ambush or column assault on hills or mountain |
| `o_vau` | playable | (built in) | everything else |

The first matching entry in list order wins. A new map is one entry; nothing in code changes.

### R5A: ground made for the place (`field`)

In the valley the registry is `micro.json` → `battlefields`: a praetor's camp keeps `roman_camp`, a fight at a ford or a
bridge keeps `o_vau`, and everything else is `field`. A `field` has no file: `BattlefieldGenerator` makes it from the
request alone, so a save with the battle waiting opens on the same ground. It reads `seed`, `site.patch` (the land and the
road round the company), `initiative`, `encounter_type`, the head counts, whether there is cargo, and one new optional field:

```json
"battlefield": {"id": "field", "scenario": "", "wanted": "", "heading": [1.0, 0.0]}
```

`heading` is the way the Romans were going; without it the road runs east. The older world keeps its fixed maps.

### R5B: battles at a place (`village`, `roman_fort`)

Two battles have rules of their own, and the request carries the place as it stood when it was frozen. Both blocks are
optional and additive; `sentinel.encounter.request` stays at version 1. Without the block the encounter is fought as before.

**A raided village.** A `defesa-aldeia` within `valley.village_km` of the houses gets `battlefield.id = "village"` and:

```json
"site": {"village": {"id": "vau", "name": "Vau", "raid": "punish", "families": 25, "look": {}, "elapsed": 0.0,
  "warned": true, "militia": 6, "way_in": "east-trail", "ours": "south-road"}}
```

- `raid`: `punish` burns houses and takes people; `tribute` and `requisition` load the granary.
- `elapsed`: how much of the raid was over when the company arrived, 0 to 1. `warned`: we were there first.
- `militia`: the village's own men in the fight. They are nobody's warriors: never in `result.warriors`.
- `look`: what `VillageLook` gives the village scene, so it is the same village as the one that is visited.

**A Roman camp.** `Encounters.assault` freezes the new type `assalto-forte` (`sides[1].source.kind = "fort"`, the garrison as
its men, objectives `storm-camp` and `burn-stores`) with `battlefield.id = "roman_fort"` and:

```json
"site": {"fort": {"id": "fort_alta", "name": "Castra Alta", "side": "south", "food": 30, "night": false}}
```

What happened comes back in `telemetry`, is checked by `Encounters._validate_place` against the request and applied once:

| Block | Fields | Refused when |
|---|---|---|
| `telemetry.village` (`sentinel.village.result/1`) | `raid`, `abandoned`, `harm.{stores,houses,people}` as shares, `people`, `houses`, `militia` | another raid, a share outside 0 to 1, more militia dead than came |
| `telemetry.fort` (`sentinel.fort.result/1`) | `fell`, `court`, `stores` (share of the work done), `food`, `taken`, `burnt`, `alarm_s` | `taken + burnt` above the stores in the request, `fell` without a victory |

A provider that leaves the block out still gets a result applied: all or nothing, by `outcome`.

### R5C: men who come to help, and a chief who falls

Both are additive: a request or a result without these fields is as valid as before.

- `sides[0].allies`: `[{"id": "warband" | <settlement id>, "men": 12}]`, whole numbers above zero, each id once. They are
  counted, not named: never in `sides[0].warriors` nor in `result.warriors`. The map puts each group in a band of its own.
- `telemetry.allies`: `[{"id", "men", "dead"}]`. Refused: an ally who was not in the request, or more dead than came.
- `field_held`: won, with nobody of the other side left standing on the field. Where it is true and the rules have
  `health.found_alive`, the adapter reports some of the men who fell, and Viriato always, as `wounded` with
  `health_after = health.grave_health` instead of `dead`. A `dead` Viriato ends the campaign.

## What a provider must do to make a map `playable`

1. **Read the map from the request.** Load `battlefield.scenario` (e.g. `HybridEncounterAdapter.load_imported_scenario`
   on the multi-scenario branch, which wraps `ScenarioMapLoader.apply`). Refuse with `encounter_failed` if the file
   does not validate. Never fall back silently to another map.
2. **Fight with the real roster.** The Lusitanian side is `request.sides[0].warriors`, one soldier per warrior id, in the
   player's groups. A scenario's own squads are positions only (spawn anchors, prep anchors), never a roster. Roman head
   counts come from `request.sides[1].groups`.
3. **Return the same result.** `sentinel.encounter.result` v1, every warrior id of the request exactly once,
   `encounter_id` and `snapshot_revision` echoed. The campaign applies it once under its receipt (`Encounters.apply`);
   a second apply is refused. The battle never writes campaign state.
4. **Stay deterministic.** Use `request.seed`; the same request gives the same result.
5. **Pass the checks** before the registry entry is flipped: `tools/test_hybrid_combat.gd`, `tools/e2e_hybrid.gd`,
   the campaign suite, and a new test that freezes a request for that map, plays it and applies the result once.

Flipping `status` to `playable` is the only campaign change; the owner approves it per map.

## Balance is not part of this contract

The multi-scenario branch measured pacing (Mountain Pass battles end in ~10 s; morale cascades, flank crits, no AI
stamina) and proposes five structural rebalance levers. **None of them is integrated here**, by the brief. Selecting a
map changes where a fight happens, never its rules. Combat balance lands only after the owner approves it, in its own
branch, and then reaches every map at once.

## State of the multi-scenario branch (read, not merged)

- Based on older hybrid V2 history (merge base `16564d5`); it predates the campaign hybrid adapter already on this
  branch (`HybridCampaignAdapter`), so `hybrid_sim.gd` and `hybrid_main.gd` will conflict and need a reviewed merge.
- `HybridSim.start_encounter(data, mode, seed)` removes the hard-coded O Vau layout: the piece a provider needs for
  point 1 above.
- It fixes two impassable points in `mountain-pass-ambush.json` (`bears`, `barricade.west-verge`). That data fix can be
  taken on its own after review; until then `mountain_pass` stays `pending`.
- The high-ground threshold change (`>= 2`) is a rule change and counts as balance.

## Oxthraca

`world_rules.places.oxthraca.local_scene` registers Freebuff's scene as `oxthraca_local_scene`, status `pending`. Until it
is ready the labelled `AbstractLocationResolver` plays the visit. The place's ten finds are, index for index, the
scenario's ten discoveries (`finds[i].discovery == discoveries[i].id`); finds 0 and 1 keep the V3 rewards so saves that
already searched Oxthraca stay right, the other eight are `lore` (seen, nothing carried away). The ruins are also the
`oxthraca_ruins` battlefield, pending. Oxthraca remains a speculative reconstruction (history category `disputed`).
