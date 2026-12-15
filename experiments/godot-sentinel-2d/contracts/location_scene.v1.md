# Location scene contract v1

`sentinel.location.scene` is the handoff between the campaign's location visit (`contracts/location_visit.v1.md`) and a
playable local scene. It adds one step to the existing contract: the campaign hands the visit to a scene, the scene
plays it, and the scene returns the same `sentinel.location.exit` v1 result the campaign already validates and applies.

The campaign remains the only owner of state. A scene never writes campaign saves, inventory, time, warriors or
chronicle entries. It writes only its own discovery file and the return document.

Implemented by:

| File | Role |
| --- | --- |
| `scripts/exploration/location_scene_contract.gd` | Builds the entry document and the exit result. |
| `scripts/exploration/location_scene_2d.gd` | Plays a `sentinel.godot2d.scenario/1` exploration export. |
| `scripts/exploration/exploration_avatar_2d.gd` | Direct control of Viriato on the existing Vau frames and map rules. |
| `scripts/exploration/location_visit_state.gd` | Persists read discoveries per location. |
| `scenes/oxthraca_exploration.tscn` | Oxthraca's instance of the reusable scene. |

## Lifecycle

1. The campaign calls `Locations.enter(state, ctx, "oxthraca")` and freezes the request in
   `state.locations.pending`. World time stops.
2. The campaign adapter reads the request and the location's exploration export, then calls
   `LocationSceneContract.entry(data, request.visit_id)`.
3. The scene loads the export, places Viriato at `spawn`, loads `persistence.key` and plays the visit.
4. The player leaves through an authored exit. The scene builds `LocationSceneContract.exit_result(...)`, writes it and
   shows the end card.
5. The adapter passes that document to `Locations.apply(state, ctx, result)`. The existing validator applies it once
   under the visit receipt.
6. `Locations.validate` rejects a second delivery (`already_applied`), an unknown visit (`no_pending`), a find that was
   not offered (`not_offered:<i>`), an unknown warrior and an out-of-range time (`hours`).

## Entry document (`sentinel.location.scene`, v1)

Real sample: `contracts/samples/location_scene_request.json` (Oxthraca, visit 3). A sample result is
`contracts/samples/location_scene_result.json`.

```json
{
  "contract": "sentinel.location.scene",
  "contract_version": 1,
  "provider": { "id": "oxthraca_local_scene", "version": 1, "is_abstract": false },
  "location": { "id": "oxthraca", "kind": "ruin", "cell": [71, 38], "era": "attested_uncertain", "terrain": "hills" },
  "entry": { "state": "arrived", "visit_id": "visit-0003", "campaign_id": "campaign-147", "from": "campaign",
             "weather": "rain", "world_time": null, "company": null },
  "spawn": { "px": [504, 600], "tile": [31, 37], "facing": "north" },
  "persistent_discoveries": [
    { "id": "oxthraca-ruins.discovery.cold-hearth", "find": 0, "kind": "hearth",
      "label": "The cold hearth", "object_id": "oxthraca-ruins.campfire.great-hearth",
      "note": "Ash, flat stones, a ring of burnt earth. No one has cooked here for a long time.",
      "px": [504, 360], "tile": [31, 22] }
  ],
  "exits": [ { "id": "west-track", "name": "west track", "rect": [0, 336, 112, 96], "center": [22.8, 384] } ],
  "persistence": { "key": "oxthraca", "fields": ["discovered"], "scope": "campaign" },
  "return": { "contract": "sentinel.location.exit", "contract_version": 1, "taken": "campaign-owned",
              "discovered_in": "provider.discovered", "applied_by": "Locations.apply" }
}
```

| Field | Meaning |
| --- | --- |
| `location` | Campaign location id, kind, cell, era and terrain. The scene displays no changing campaign state. |
| `entry.state` | `arrived` for a visit started from the campaign map. |
| `entry.visit_id` | Echoed in the result so `Locations.apply` can match the pending visit. |
| `entry.campaign_id` | Optional campaign id. The adapter must key `state_path` by it so two campaigns do not share discoveries. |
| `entry.world_time`, `entry.company` | Optional campaign context. The scene does not need it and does not change it. |
| `spawn` | Feet position in world pixels and the matching tile. The scene starts the figure here. |
| `persistent_discoveries` | Stable ids in authored order, with `find` index, label, note and pixel/tile position. |
| `exits` | The authored ways out, with the zone rectangle and centre. |
| `persistence.key` | The discovery file is per location id. A second visit reads the same ids. |
| `return` | The exact campaign contract the scene returns. |

The scene accepts this document through its `entry_path` property. When it is set, the document's visit id, spawn and
discovery list win over the export; the exit zones still come from the export. Without it, the scene builds the same
document from the export for a standalone visit.

## Discovery state

**In a campaign (V0.7).** `GameRoot` opens the scene in the same process and sets `campaign_entry` (built by
`LocationSceneAdapter.scene_entry` from the frozen request) and `known_discoveries` (the discovery ids of the finds the
save records in `state.locations.visited.<id>.taken`). `state_path` and `exit_path` are empty, so the scene reads and
writes no file. The campaign save is the only discovery record: a new campaign, an older save slot and the standalone
scene never see each other's discoveries. `LocationSceneAdapter.to_result` sets `taken` to the finds whose discovery
was read this visit and that the request offered, and `Locations.apply` applies it once. Inside a campaign `Esc` does
nothing; only an exit closes the visit, and `E` on the end card returns to the map.

**Standalone.**

`LocationVisitState` writes `user://oxthraca/visit_state.json` for the standalone Oxthraca scene. A campaign adapter must
pass a `state_path` inside the campaign's own save area, keyed by `campaign_id`; otherwise discoveries would leak
between campaigns:

```json
{ "format": "sentinel.location.scene.state/1", "location": "oxthraca", "visit_count": 2,
  "discovered": ["oxthraca-ruins.discovery.gate-stone", "oxthraca-ruins.discovery.cold-hearth"] }
```

- Ids are stored in authored find order, not play order.
- A read discovery is never new again. The prompt adds `read before`; the note card can still be opened.
- `visit_count` counts entries, not findings. Deleting the file is the only reset.
- The file holds no rewards, health, time or inventory.

## Exit state

The three Oxthraca exits are `west-track`, `east-track` and `hidden-cleft`. A low threshold of worn stones marks each
one. Standing in the zone changes the prompt to `[E] Leave by the <name>`. `E` closes the visit; movement and further
interaction stop. `Esc` closes the standalone window without a result, so only an exit returns to the campaign.

## Return document (`sentinel.location.exit`, v1)

```json
{
  "contract": "sentinel.location.exit",
  "contract_version": 1,
  "visit_id": "visit-0003",
  "outcome": "done",
  "taken": [],
  "hurt": [],
  "hours": 1.5,
  "provider": {
    "id": "oxthraca_local_scene", "version": 1, "is_abstract": false,
    "scene_contract": "sentinel.location.scene/1",
    "location": "oxthraca", "exit": "west-track",
    "discovered": ["oxthraca-ruins.discovery.cold-hearth"],
    "discovered_finds": [0]
  }
}
```

- `taken` stays empty. The scene grants no loot, food, silver, fame or recruits. Rewards stay campaign metadata.
- `provider.discovered` lists the ids read **during this visit**. `discovered_finds` holds the matching find indexes in
  authored order. The campaign decides whether a find becomes a reward, using its own `offers` and rules.
- `hours` is play time at one in-game hour per real minute, capped by `max_hours` (4 for Oxthraca) and snapped to 0.1.
- `hurt` stays empty: the place has no combat.
- The provider id is `<location>_local_scene`, version 1, `is_abstract: false`, so the abstract resolver is not used.

`Locations.validate` accepts this document unchanged. The test
`tools/test_oxthraca_exploration.gd` checks that with a stand-in pending visit.

## Reuse for a village, sanctuary or ruin

1. Author an exploration export with the tactical toolkit (`exploration.location`, `spawn`, `discoveries`, `exits`).
2. Add a scene whose root uses `LocationScene2D`; set `scenario_path`, `state_path`, `exit_path`, `visit_id`, title and
   subtitle.
3. Give every discovery a stable id of the form `<scenario>.discovery.<slug>` and a `find` index in the campaign's
   place spec.
4. Keep the entry and result documents unchanged. Only the location id and provider id change.
5. Leave combat, Romans, battle timers, loot and write-back to the campaign and its encounter contract.

## What a scene must not do

- Write `state.locations`, `state.company`, `state.hours`, `state.chronicle` or any campaign file.
- Add a battle timer or a Roman encounter.
- Award items, silver, food, fame or warriors.
- Use permanent glowing markers, floating icons or enchanted effects.
- Invent a second campaign or save format.
