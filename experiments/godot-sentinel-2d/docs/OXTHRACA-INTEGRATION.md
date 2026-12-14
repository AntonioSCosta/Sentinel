# Oxthraca integration notes

This branch publishes a location and its data. It does not connect the location to the campaign, and it does not add a
character controller or an exploration engine.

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
  "taken": [0, 7],
  "hurt": [],
  "hours": 3.5,
  "provider": { "id": "oxthraca_local_scene", "version": 1, "is_abstract": false }
}
```

The local scene must return only what happened. `Locations.apply` validates the result and applies it once. The scene
must not write `state.locations`, inventory, time or chronicle entries directly.

## What is ready

- Location id, kind, cell, era and terrain in `exploration.location`.
- Viriato spawn in `exploration.spawn` and `exploration.spawn_tile`.
- Camera focus and zoom for a local scene.
- Ten persistent discovery ids with `object_id`, `find`, `label`, `note`, pixel and tile positions.
- Four entrances and three exits.
- Authored routes and navigation validation.
- No Roman column, no preparation anchors and no battle timer.

## What is not connected

- No `Locations.enter` call is made.
- No `sentinel.location.exit` result is produced.
- No discovery is awarded.
- No campaign state is read or written.
- No Viriato controller is added.

## Direct control of Viriato

The hybrid branch `experiment/sentinel-2d-hybrid-combat-v2` owns the direct-control adapter. This branch must not copy
it. A future integration should:

1. Read the location request and the Oxthraca export.
2. Use the hybrid adapter for direct control, or a future local-scene controller.
3. Place Viriato at `exploration.spawn`.
4. Let the player walk the authored routes and approach discovery points.
5. Return `taken` indexes for the finds the player actually takes.
6. Return `hours`, `hurt` and `outcome`; let `Locations.apply` change the campaign.

The preview scene is not that controller. It only moves the camera.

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
- `godot --headless --path experiments/godot-sentinel-2d --script res://tools/test_oxthraca_scenario.gd`
- Confirm the campaign's `world_rules.places` entry uses `id: "oxthraca"` and the same find order.
- Confirm the local scene returns `taken` only for offered finds.
