# Oxthraca: exploration scenario

Oxthraca is an experimental exploration location built with the existing tactical toolkit. It is a ruined Lusitanian
settlement, abandoned before the campaign. The layout is an artistic reconstruction: the exact historical appearance
and coordinates are uncertain.

This branch adds a location, not an exploration engine. The preview is a camera viewer over the existing map and
renderer. It has no character controller, no combat, no discovery rewards and no campaign writes.

## Files

| File | Purpose |
| --- | --- |
| `data/scenarios/oxthraca-ruins.spec.json` | Authored `sentinel.scenario/1` specification. |
| `data/scenarios/oxthraca-ruins.json` | Exported `sentinel.godot2d.scenario/1` scenario. |
| `scenes/oxthraca_preview.tscn` | Navigable visual preview. |
| `scripts/oxthraca_preview.gd` | Loads the export, builds the existing map renderer and camera. |
| `tools/test_oxthraca_scenario.gd` | Export, navigation, discovery and renderer checks. |
| `docs/oxthraca/` | Real renderer screenshots. |

## The place

The settlement sits on a south-facing slope below a broken north scarp. Four standing stone-based roundhouses and two
collapsed footings ring an open gathering place. A cold hearth marks the centre. Low broken walls close the gaps
between the houses. The south causeway enters through a fallen gate; an overgrown orchard track comes in from the west;
an east postern leads to the high ground and the lookout. A narrow cleft behind the north cliff is the hidden way out.

The site has four entrances and three exits:

- south causeway (main entrance),
- west orchard track,
- east postern,
- north cleft (hidden entrance and exit).

Exits: west track, east track, hidden cleft.

The east lookout is the elevated defensive position. It sees the south road and the cleft. The cleft is concealed by
the cliff and the north wood. The west orchard and east thicket are concealed areas. The old granary, forge, cart,
cairn, gate stone and hearth are discovery locations.

## Authored layout

- 180 × 140 m field, 64 × 40 Godot tiles.
- 4 standing roundhouses, 2 collapsed footings, 2 gates, 6 collapsed wall lines.
- 1 watchtower, 1 cold hearth, 1 granary, 3 abandoned equipment traces, 3 concealment areas, 2 old trap sites.
- 10 discoveries with stable ids and `find` indexes 0–9.
- 5 authored routes: south approach, west overgrown, east postern, hidden cleft, high ground.
- 4 entrances, 1 Viriato spawn, 3 exits.
- No Roman column, no preparation anchors, no battle timer.

## Discoveries

| Find | Id | Place | Trace |
| --- | --- | --- | --- |
| 0 | `oxthraca-ruins.discovery.cold-hearth` | central gathering place | ash, flat stones, burnt earth |
| 1 | `oxthraca-ruins.discovery.chief-house` | chief's roundhouse | broad footing, fallen roof, east-facing threshold |
| 2 | `oxthraca-ruins.discovery.old-granary` | raised store | swept floor, grain in the cracks |
| 3 | `oxthraca-ruins.discovery.forge` | smith's workshop | cold slag, broken hammer, blackened stone |
| 4 | `oxthraca-ruins.discovery.lookout` | eastern height | tower base over the road and cleft |
| 5 | `oxthraca-ruins.discovery.gate-stone` | south gate | worn hinge stone, open gate |
| 6 | `oxthraca-ruins.discovery.hidden-cleft` | north scarp | narrow cut, wind, a way through |
| 7 | `oxthraca-ruins.discovery.cairn` | north of the plaza | loose stones, no name, no goods |
| 8 | `oxthraca-ruins.discovery.overgrown-orchard` | west wood | unpruned trees, soft leaf ground |
| 9 | `oxthraca-ruins.discovery.abandoned-cart` | south-east of the plaza | one wheel, cracked axle, abandoned load |

Each discovery names an authored object with `object_id`. The ids are persistent and survive export. They are metadata:
nothing in this branch awards a find or changes the campaign.

## Preview

```powershell
godot --path experiments/godot-sentinel-2d --resolution 1280x720 res://scenes/oxthraca_preview.tscn
```

Controls: WASD or arrows pan, mouse wheel zooms, Shift pans faster, Esc closes. The preview starts at the south
causeway and frames the gathering place. It uses the rain atmosphere for an austere, overcast reading.

The preview is not a game. Viriato is not spawned as a controllable figure. The export carries his spawn point and the
location block so a future local scene or the hybrid direct-control adapter can use them.

## Screenshots

All screenshots are real 1280 × 720 frames from the Godot renderer, not mock-ups.

| Image | View |
| --- | --- |
| `docs/oxthraca/01-overview.png` | settlement, four houses, footings, walls and gathering place |
| `docs/oxthraca/02-south-gate.png` | south causeway and gate |
| `docs/oxthraca/03-gathering.png` | central hearth and ring of houses |
| `docs/oxthraca/04-lookout.png` | eastern high ground and tower |
| `docs/oxthraca/05-hidden-cleft.png` | north scarp and the cleft |
| `docs/oxthraca/06-west-orchard.png` | overgrown west approach |
| `docs/oxthraca/07-ruin-footing.png` | collapsed footing and broken wall course |

## Validation

```sh
node tools/sentinel-map-tool.mjs validate --in experiments/godot-sentinel-2d/data/scenarios/oxthraca-ruins.spec.json
node tools/sentinel-map-tool.mjs godot2d --in experiments/godot-sentinel-2d/data/scenarios/oxthraca-ruins.spec.json
node --test tests/tactical-toolkit.test.mjs
```

Results on this branch:

- Toolkit validation: valid, 0 warnings.
- Export: 64 × 40 tiles, 366 props, 0 preparation anchors, 3 exits, 10 discoveries.
- JS toolkit suite: 22 passed, 0 failed.
- Godot Oxthraca check: 22 passed, 0 failed. Every discovery and exit is reachable from the Viriato spawn.
- The preview scene loads, builds the tactical camera and the map renderer, and draws 2 footings and 6 wall lines.

The Godot check also confirms that the export contains no Roman column, no preparation anchors and no battle timer.

## Art requirements

Astra owns final artwork. The preview uses provisional silhouettes from existing Vau textures:

- standing roundhouse: `hut`, desaturated;
- collapsed footing and wall: procedural stone blocks plus `granite` rubble;
- gate: two `bluff` posts and a fallen `logs` lintel;
- tower: `bluff` and `granite`;
- hearth: procedural stone ring and dark ash.

Final art needs:

1. A roofless Lusitanian roundhouse footing set: low stone wall, broken doorway, collapsed roof beams.
2. A collapsed dry-stone wall set with corners, gaps and rubble, in the same palette as the cliff faces.
3. A ruined gate: two stone posts, fallen lintel, worn threshold.
4. A ruined watchtower base: stone stump, no standing timber, clear sightline.
5. A cold hearth and ash pit, and a dry well if one is added.
6. Rain, overcast and dusk variants that keep the settlement readable.

Do not add permanent circles under figures, glowing markers, enchanted effects or a second renderer.

## Limits

- The preview is camera-only. It does not test direct control, interaction or discovery flow.
- The discovery list is metadata. No find is awarded, no inventory changes and no chronicle line is written.
- The location visit contract is not connected in this branch. See `docs/OXTHRACA-INTEGRATION.md`.
- The ruin masonry is provisional and drawn by the existing renderer. It is not final art.
- The site is tuned for exploration readability, not combat balance.
- The rain atmosphere is fixed in the preview; the renderer still supports day and night.
