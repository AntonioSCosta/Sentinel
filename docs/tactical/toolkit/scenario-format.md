# Scenario format `sentinel.scenario/1`

One JSON object describes one tactical map: terrain composition, objects, routes, objectives, approaches and campaign
metadata. It is plain data. `compileScenario` turns it into the baked map and navigation the tactical simulation reads.

Version string: `sentinel.scenario/1`. A spec without `format` is accepted and stamped with this version. Any other
version is rejected (`FORMAT`).

## Top level

| Field | Type | Required | Meaning |
| --- | --- | --- | --- |
| `format` | string | no | `sentinel.scenario/1` |
| `id` | string | yes | Lowercase id, `[a-z0-9-]`, 2–49 chars. Part of every object id |
| `title` | string | no | English display title |
| `notes` | string | no | Designer note, not shown in game |
| `size` | `{w, h}` | yes | Playable field in metres |
| `seed` | integer | no | Composition seed (default 1). Same seed and data give the same grid |
| `cell` | number | no | Terrain bake cell in metres (default 2) |
| `margin` | number | no | Diorama margin around the field (default 30 % of the longer side) |
| `terrain` | object | no | Terrain composition, see below |
| `objects` | array | no | Scenario objects |
| `routes` | array | no | Authored routes (tactical options, review aids) |
| `objectives` | array | no | Objective points |
| `extractions` | array | no | Extraction points |
| `entrances` | array | no | Approach points, usually enemy entry |
| `spawns` | array | no | Starting groups for the player side |
| `metadata` | object | no | Campaign selection data (P4) |

## Terrain composition

Every primitive is data, so a spec can be saved, diffed, exported and regenerated.

```json
"terrain": {
  "base": "prado",
  "relief": {
    "base": 5, "roughness": 0.8, "heathAbove": 12,
    "hills": [{ "x": 60, "y": 55, "r": 62, "height": 11 }],
    "ridges": [{ "pts": [{ "x": 0, "y": 14 }, { "x": 220, "y": 12 }], "width": 30, "height": 25 }],
    "walls": [{ "pts": [{ "x": 0, "y": 56 }, { "x": 58, "y": 57 }], "width": 9, "height": 15 }],
    "slopes": [{ "axis": "x", "from": 0.1, "to": 0.9, "drop": 8 }]
  },
  "rivers": [{
    "id": "south-river",
    "pts": [{ "x": 0, "y": 138 }, { "x": 210, "y": 132 }],
    "width": { "start": 4, "end": 7 },
    "depth": 1.3, "bank": 7,
    "fords": [{ "id": "cart-ford", "along": 160, "halfWidth": 9, "depth": 0.25 }]
  }],
  "roads": [{ "id": "gate-road", "pts": [{ "x": 72, "y": 170 }, { "x": 61, "y": 76 }], "width": 4.5 }],
  "paths": [{ "id": "west-path", "pts": [{ "x": 0, "y": 104 }, { "x": 56, "y": 80 }], "width": 1.8 }],
  "forests": [{ "kind": "souto", "poly": [{ "x": 0, "y": 20 }, { "x": 48, "y": 40 }], "threshold": 0.42 }],
  "patches": [{ "kind": "seco", "circle": { "x": 80, "y": 40, "r": 20 }, "density": 0.45 }],
  "terraces": [{ "poly": [{ "x": 96, "y": 96 }, { "x": 140, "y": 120 }], "step": 1.2 }],
  "cliffs": [{ "id": "north-ridge", "pts": [{ "x": 60, "y": 8 }, { "x": 210, "y": 14 }], "width": 6, "jag": 2.6 }],
  "rocks": [{ "id": "river-stones", "area": { "circle": { "x": 92, "y": 124, "r": 22 } }, "count": 5, "radius": [1.5, 3.5] }]
}
```

| Primitive | Effect |
| --- | --- |
| `relief.hills` | Rounded elevation, `height` metres at the centre, `r` metres of influence |
| `relief.ridges` | Ridge along a polyline; `width` is the slope band |
| `relief.walls` | Narrow rock wall along a polyline; combine with `cliffs` for an organic painted face |
| `relief.slopes` | General rise across `x` or `y`, from `from` to `to` (0–1 of the field) |
| `rivers` | Monotonic downstream level, variable width (`start`→`end`, organic noise), banks, fords. Roads crossing a river get a ford automatically unless one is within 14 m |
| `roads` | Smoothed profile, pinned to the water level at a ford, flattened bed and shoulders |
| `paths` | Narrow trail, painted as `trilho`. Does not flatten much: keep them off cliff bands |
| `forests` | `kind` + `poly` + density mask (`threshold` at `scale` metres): uneven cover, not a filled rectangle |
| `patches` | Any ground kind inside `poly`, `circle` or `line`, with an optional density mask |
| `terraces` | Quantised steps inside a polygon |
| `cliffs` | Jagged painted rock band plus `relief.walls`-style height |
| `rocks` | Deterministic scatter inside a circle or polygon, clear of roads, paths and other rocks |

Ground kinds are the existing terrain ids: `prado`, `seco`, `urze`, `souto`, `sobreiral`, `granito`, `agua`, `vau`,
`estrada`, `trilho`, `socalco`, `clareira`. Their tactical values live in `src/tactical/terrain.js`; this format only
paints them.

## Objects

```json
{ "kind": "gate", "id": "roman-outpost.gate.west-gate", "at": { "x": 122, "y": 52 }, "rotation": 0, "state": "closed", "meta": {} }
```

- `id` must be `<scenario>.<kind>.<slug>` and unique inside the scenario. Ids persist across saves and exports.
- `at` is in field metres. `rotation` is radians. `state` is one of the kind's states; `meta` is free authoring data.
- Blocking objects become terrain obstacles when the scenario compiles, so navigation treats them like rock.

| Kind | Footprint (m) | Blocks movement | Cover / concealment | Interactions (`durationTicks` at 10 Hz) |
| --- | --- | --- | --- | --- |
| `bridge` | 6 | no (`collapsed`: yes) | 0 / 0 | cross 0, cut 60 |
| `gate` | 3 | no | 0.3 / 0 | open 15, bar 25, breach 80 |
| `barricade` | 3.5 | yes | 0.6 / 0.1 | dismantle 40, burn 50 |
| `roundhouse` | 6 | yes | 0.8 / 0.2 | search 40, burn 70 |
| `watchtower` | 3 | yes | 0.5 / 0 | climb 20, burn 60; sight 60 m |
| `supply-depot` | 4 | no | 0.2 / 0 | search 30, burn 45, carry 25 |
| `prisoner-enclosure` | 6 | yes | 0.2 / 0 | free 50, guide 60 |
| `abandoned-equipment` | 2 | no | 0.15 / 0.15 | salvage 30, inspect 20 |
| `rock-formation` | 3.5 | yes | 0.8 / 0.3 | climb 25 |
| `trap-site` | 3 | no | 0 / 0.2 | prepare-trap 35, disarm-trap 25 |
| `concealment` | 5 | no | 0.1 / 0.5 | hide 0, watch 0 |
| `extraction-point` | 3 | no | 0 / 0 | extract 0 |
| `campfire` | 2 | no | 0 / 0 | light 20, douse 15 |

No kind stores hit points, damage, loot or campaign effects. Those belong to the combat and campaign owners.

Labels and interaction text are English authoring text. When the game surfaces them, add keys such as
`scenario.object.<kind>.name` and `scenario.object.<kind>.<action>` to `src/i18n/catalogs/` for English and `pt-PT`
instead of shipping the raw labels.

## Routes, objectives, approaches

```json
"routes": [{ "id": "west-path", "side": "lusitanos", "purpose": "west approach", "pts": [{ "x": 0, "y": 104 }, { "x": 56, "y": 82 }] }],
"objectives": [{ "id": "hold-gate", "kind": "hold", "at": { "x": 62, "y": 78 }, "label": "Hold the south gate" }],
"entrances": [{ "id": "south-road", "side": "romanos", "at": { "x": 72, "y": 168 } }],
"spawns": [{ "id": "watchmen", "side": "lusitanos", "men": 5, "role": "guerreiro", "at": { "x": 52, "y": 88 } }],
"extractions": [{ "id": "north-ridge", "side": "lusitanos", "at": { "x": 120, "y": 24 } }]
```

Compiled values add `height` and, for routes, `length` and `cost` (navigation cost; `Infinity` means blocked).
`kind` is free authoring vocabulary (`hold`, `breach`, `search`, `cross`, `reach`, `seize`, `rescue`, `recover`,
`block`). The campaign maps it to its own consequences.

## Campaign metadata (P4)

```json
"metadata": {
  "encounterTypes": ["ambush"],
  "region": "lusitania-highlands",
  "terrain": ["mountain-pass", "rocky", "forest"],
  "settlement": "none",
  "weather": ["clear", "fog", "rain"],
  "timeOfDay": ["dawn", "day", "dusk"],
  "objectives": ["ambush", "block-road"],
  "sizes": ["medium"]
}
```

`selectScenario(candidates, query)` treats `encounterType`, `settlement` and every `query.objectives` id as hard
constraints. `region`, `terrain`, `weather`, `timeOfDay` and `size` score the match. Ties break by scenario id.

## Validation codes

| Code | Severity | Fails when |
| --- | --- | --- |
| `FORMAT` | error | Unknown format string |
| `SCENARIO_ID` | error | Invalid id |
| `UNKNOWN_KIND` | error | Object kind not in the catalogue |
| `INVALID_ID` | error | Object id is not `<scenario>.<kind>.<slug>` |
| `DUPLICATE_ID` | error | Two objects, objectives, routes or approaches share an id |
| `OUT_OF_BOUNDS` | error / warning | Object lies outside the field / touches the edge |
| `BLOCKED_ENTRANCE` | error / warning | No passable exit within 8 m of an entrance / entrance cut off from the others |
| `UNREACHABLE_OBJECTIVE` | error | Objective on impassable ground or no path from any entrance or spawn |
| `INACCESSIBLE_EXTRACTION` | error | Extraction unreachable, including by the band |
| `OVERLAPPING_OBJECTS` | error / warning | Footprints overlap: error when both block movement |
| `TERRAIN_COLLISION` | error | Blocking object in water, intact bridge deck not passable, ground object on rock |
| `BLOCKED_PATH` | error / warning | Authored route crosses impassable terrain / starts off the walkable grid |
| `INVALID_ELEVATION` | error | Route climbs more than 1.15 m per metre |
| `ROUTE_DETOUR` | warning | Route costs more than four times the direct path |
| `ROUTE_IN_WATER` | warning | Route enters deep water away from a ford |
| `NO_ROUTES` | warning | No authored routes |
| `NO_METADATA` | warning | No campaign metadata |
| `COMPILE_ERROR` | error | The spec cannot be normalised or compiled |

## Export format `sentinel.terrain-export/1`

For the Godot demo and the art pass only:

```text
{ format, export, scenario, title, seed, size,
  grid: { x0, y0, cell, nx, ny, heights[], kinds[] },
  palette: { kind: [r, g, b] },
  objects[], routes[], objectives[], extractions[], entrances[], fords[], metadata }
```

`heights` are metres rounded to 0.1; `kinds` are ground kind names in row-major order. The simulation grid is not
replaced by this export.

## Minimal example

```json
{
  "format": "sentinel.scenario/1",
  "id": "ford-skirmish",
  "size": { "w": 120, "h": 90 },
  "seed": 11,
  "terrain": {
    "relief": { "base": 3, "roughness": 0.4 },
    "rivers": [{ "id": "river", "pts": [{ "x": 0, "y": 50 }, { "x": 120, "y": 46 }], "width": { "start": 4, "end": 6 }, "fords": [{ "along": 60, "halfWidth": 8 }] }],
    "roads": [{ "id": "road", "pts": [{ "x": 10, "y": 0 }, { "x": 100, "y": 90 }], "width": 4 }]
  },
  "objects": [{ "kind": "campfire", "id": "ford-skirmish.campfire.camp", "at": { "x": 84, "y": 30 } }],
  "routes": [{ "id": "north-bank", "pts": [{ "x": 6, "y": 30 }, { "x": 110, "y": 34 }] }],
  "objectives": [{ "id": "hold-ford", "at": { "x": 60, "y": 52 } }],
  "entrances": [{ "id": "west", "at": { "x": 4, "y": 30 } }],
  "extractions": [{ "id": "east", "side": "lusitanos", "at": { "x": 116, "y": 34 } }],
  "metadata": { "encounterTypes": ["skirmish"] }
}
```
