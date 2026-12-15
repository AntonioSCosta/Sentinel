# Oxthraca integration notes

> **V0.7 (`integration/sentinel-open-world-v07`):** connected. The place panel's **Enter** opens this scene from the
> campaign with the real visit id; discoveries persist in the campaign save; a read discovery becomes its find once;
> the abstract resolver no longer plays Oxthraca. See `contracts/location_scene.v1.md`, "Discovery state", and
> `docs/OPEN-WORLD-V07.md`. The sections below describe the branch as it was handed over.

This branch publishes a playable location and its data. It does not connect the location to a campaign session. The
local scene plays the visit and returns the canonical result; a campaign adapter passes the visit id and calls
`Locations.apply`. Full handoff: `contracts/location_scene.v1.md`.

## Location visit contract

The World Expansion V3 contract is `contracts/location_visit.v1.md`. Oxthraca maps to it as follows.

Request (`sentinel.location.enter`, v1):

```json
{
  "contract": "sentinel.location.enter",
  "contract_version": 1,
  "location": {
    "id": "oxthraca",
    "kind": "ruin",
    "cell": [71, 38],
    "era": "attested_uncertain",
    "terrain": "hills"
  },
  "offers": [
    { "find": 0, "kind": "items", "items": ["falcata"] },
    { "find": 7, "kind": "fame", "n": 2 }
  ],
  "limits": { "max_hours": 4, "attention_on_entry": 0 }
}
```

The request's `offers[].find` indexes the place's finds. In this scenario, `find` 0–9 matches the ten discovery
entries in `data/scenarios/oxthraca-ruins.json`. The campaign owns the actual find contents; the scenario owns only the
location, the stable discovery ids and the spatial points.

Exit (`sentinel.location.exit`, v1):

```json
{
  "contract": "sentinel.location.exit",
  "contract_version": 1,
  "visit_id": "visit-0003",
  "outcome": "done",
  "taken": [],
  "hurt": [],
  "hours": 1.5,
  "provider": { "id": "oxthraca_local_scene", "version": 1, "is_abstract": false,
    "exit": "west-track", "discovered": ["oxthraca-ruins.discovery.cold-hearth"],
    "discovered_finds": [0] }
}
```

The local scene must return only what happened. `Locations.apply` validates the result and applies it once. The scene
must not write `state.locations`, inventory, time or chronicle entries directly. `taken` stays empty: the scene grants
no loot. If the campaign wants to reward a read discovery, the adapter maps `provider.discovered_finds` through the
campaign's own offers and rules before it builds the final result.

## What is ready

- Playable scene `scenes/oxthraca_exploration.tscn` with direct control of Viriato.
- Reusable runtime `LocationScene2D`, avatar, HUD, discovery state and contract builder.
- Location id, kind, cell, era and terrain in `exploration.location`.
- Viriato spawn in `exploration.spawn` and `exploration.spawn_tile`.
- Follow camera with wheel zoom.
- Ten persistent discovery ids with `object_id`, `find`, `label`, `note`, pixel and tile positions.
- Four entrances and three exits; all three exits close the visit with a canonical result.
- Discovery state kept in `user://oxthraca/visit_state.json` between visits.
- Authored routes and navigation validation.
- No Roman column, no preparation anchors, no battle timer and no loot.

## What is not connected

- No `Locations.enter` call is made by this branch.
- No campaign adapter launches the scene or applies the result.
- No discovery is awarded; finds are reported as metadata.
- No campaign state is read or written.
- The player's last position is not saved; every visit starts at the authored spawn.

## Connecting the scene

1. In the campaign, call `Locations.enter(state, ctx, "oxthraca")` and keep the returned request.
2. In the adapter, build the scene entry with `LocationSceneContract.entry(data, request.visit_id)` and save it if the
   adapter runs in another process.
3. Launch `scenes/oxthraca_exploration.tscn` with the campaign `visit_id`, a state path keyed by `campaign_id` and an
   exit path. The standalone scene reads `user://oxthraca/exit_result.json` when it closes. Key the state path by the
   campaign, or two campaigns will share discoveries.
4. Pass that document to `Locations.validate` and `Locations.apply`. The result already has the right contract, visit
   id, hours, empty `taken` and empty `hurt`.
5. If the campaign decides to reward a discovery, map `provider.discovered_finds` to its offers and include those
   indexes in `taken` before applying. Do not let the abstract resolver play Oxthraca once the local scene exists.
6. Keep combat inside the encounter contract. The location has no battle timer and no Roman column.

The camera-only preview remains for art review; the playable scene is the local scene.

## Campaign metadata

`metadata` carries selection and presentation tags:

```json
{
  "encounterTypes": ["exploration", "ruins"],
  "region": "lusitania-oxthraca",
  "terrain": ["hillfort", "ruins", "overgrown"],
  "settlement": "oxthraca",
  "era": "attested_uncertain",
  "location_contract": "sentinel.location.enter/1",
  "art_status": "provisional"
}
```

Keep these tags separate from tactical properties (`grid.cost`, `grid.cover`, `grid.elev`) and from visual assets.
Astra owns the final art. The campaign owns rewards, saves and progression.

## Suggested provider

Use a provider id such as `oxthraca_local_scene`, version 1, `is_abstract: false`. The abstract resolver must not be
used for this place once the local scene exists: it would take every find without the player walking the ruins.

## Checks before connecting

- `node tools/sentinel-map-tool.mjs validate --in experiments/godot-sentinel-2d/data/scenarios/oxthraca-ruins.spec.json`
- `node --test tests/tactical-toolkit.test.mjs`
- `godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_oxthraca_exploration.gd`
- `godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_oxthraca_scenario.gd`
- Confirm the campaign's `world_rules.places` entry uses `id: "oxthraca"` and the same find order.
- Confirm the local scene returns `taken` only for offered finds.
