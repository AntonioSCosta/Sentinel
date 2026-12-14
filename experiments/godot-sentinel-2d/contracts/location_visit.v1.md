# Location visit contract v1

`sentinel.location.enter` → `sentinel.location.exit`. This is how the campaign hands one visit to a place to
whoever plays it, and gets back what changed. Implemented in `scripts/campaign/sim/locations.gd`.

Today an **abstract resolver** plays every visit (`AbstractLocationResolver`, `info().is_abstract = true`). It takes
everything on offer in the time the place asks for. A future local scene (direct control in a settlement, refuge or
ruin) returns the same exit result. This contract adds no character controller and no combat: a fight inside a
place stays an encounter (`encounter_request.v1`).

## Lifecycle

1. `Locations.why_not(state, ctx, id)` returns `""` or the reason: `busy`, `nothing`, `unknown`, `too_far`,
   `searched` or `needs_night`.
2. `Locations.enter(state, ctx, id)` freezes the request and stores it in `state.locations.pending`. **World time
   stops** while it is pending (`WorldSim.step` returns 0), as it does for an encounter. A pending visit is saved
   and survives a reload.
3. The provider plays the visit and returns an exit result.
4. `Locations.apply(state, ctx, result)` validates the result and applies it **once**. A receipt in
   `state.locations.receipts[visit_id]` refuses a second delivery (`already_applied`). `Locations.leave` closes the
   visit with an empty result.

`Commands.investigate(state, ctx, id, resolver)` does steps 1 to 4 in one call.

## Request (`sentinel.location.enter`, v1)

```json
{
  "contract": "sentinel.location.enter", "contract_version": 1,
  "campaign_id": "…", "visit_id": "visit-0003", "snapshot_revision": 41,
  "location": {"id": "oxthraca", "kind": "ruin", "cell": [71, 38], "era": "attested_uncertain", "terrain": "hills"},
  "world_time": {"hours": 230.5, "day": 9, "hour": 14.5, "night": false},
  "weather": "clear",
  "company": {"warriors": [{"id": "w001", "name": "…", "archetype": "chefe", "health": 100, "morale": 64.0,
               "equipment": {"weapon": {"id": "i003", "kind": "falcata"}, "shield": null, "armor": null}}],
              "food": 41.5, "silver": 20, "items": [{"id": "i003", "kind": "falcata"}], "fatigue": 12.0},
  "offers": [{"find": 0, "kind": "items", "items": ["falcata", "caetra", "lanca"]}, {"find": 1, "kind": "silver", "n": 14}],
  "limits": {"max_hours": 4, "attention_on_entry": 0.0}
}
```

`offers` lists only the finds not yet taken. The `find` field is the index into the place's `finds` in
`world_rules.places`.

## Result (`sentinel.location.exit`, v1)

```json
{
  "contract": "sentinel.location.exit", "contract_version": 1, "visit_id": "visit-0003",
  "outcome": "done", "taken": [0, 1], "hurt": [{"id": "w004", "health": 70}], "hours": 4.0,
  "provider": {"id": "abstract_location_resolver", "version": 1, "is_abstract": true}
}
```

Validation (`Locations.validate`) rejects:

| Code | Reason |
|---|---|
| `contract` | wrong contract or version |
| `already_applied` | this `visit_id` already has a receipt |
| `no_pending` | no pending visit, or a different `visit_id` |
| `not_offered:<i>` | `taken` holds a find that was not offered |
| `unknown_warrior` | `hurt` names a warrior who is not in the company |
| `hours` | negative, or more than 3 × `max_hours` |

## What applying changes

- **Finds.** Each taken find is applied and recorded in `state.locations.visited[id].taken`. It is never offered
  again, so the land remembers.

  | Kind | Effect |
  |---|---|
  | `items` | added to `company.items` |
  | `food`, `silver`, `fame` | added |
  | `morale` | added to every warrior |
  | `survivors` | new warriors join (chronicle `joined_found`) |
  | `path` | opens a hidden path (`found:<place>`) |
  | `site` | reveals a site |
  | `route_intel` | Roman rounds known for `hours`, active parties placed on the map |

- **Hurt.** Warriors' health is set (clamped to 1–100).
- **Attention.** `attention_on_entry` is added to Rome's attention. The prisoner pen at Castra Hiberna adds 8.
- **Time.** `company.busy_until = now + hours`: the band stays put while the world goes on.
- **Record.** A receipt, `revision + 1`, and the chronicle line `visited`.

## Saves and persistence

All of this lives in `state.locations` (`pending`, `next_id`, `receipts`, `visited`), saved in
`sentinel.world.save` v2. A v1 save gets an empty `locations` on load (`WorldUpgrade.to_v3`).

## For a local scene (later)

Read the request, let the player walk the place, and return the exit result. The company, inventory and time come
from the request. Persistent consequences are only what the result says, so the scene never writes campaign state
directly. Entering a settlement (`Interactions` action `enter`) is shown disabled with `why = "scene_later"` until a
profile's `local_scene` is set. Settlements do not use this contract yet.
