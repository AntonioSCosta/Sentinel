# Oxthraca art handoff for Astra

This branch publishes the playable visit with provisional ruin art. Astra owns the final artwork. This document is the
handoff: what exists, what to replace, how it must fit the renderer and what must not change.

## Current state

- Standing roundhouses use the existing `hut` texture, desaturated.
- Collapsed footings, wall courses and the hearth ring are drawn procedurally with stone blocks by `MapRenderer2D`.
- The gate uses two `bluff` posts and a fallen `logs` lintel.
- The watchtower is a `bluff` stump with `granite` rubble.
- Rubble, trees, heather and rocks reuse existing Vau textures.
- The playable figure is the existing `viriato` row of `people32.png`, unchanged.

Nothing here is final art. The renderer, prop kinds and positions are stable, so final art can replace the placeholders
without new gameplay code.

## Integration rules

| Rule | Detail |
| --- | --- |
| Prop kinds stay stable | `ruin_hut`, `ruin_footing`, `ruin_wall`, `ruin_gate`, `ruin_tower`, `ruin_hearth`, `granite`, `logs`. |
| Anchor | Base centre at the prop's world position; feet touch the tile, origin at the base. |
| Scale | 16 px per tile, field 1024 × 640 px. Roundhouse footprint about 3 × 3 tiles. |
| Palette | Damp granite, ash, weathered oak, moss and dead grass. Desaturated, low contrast, rain-compatible. |
| Light | Flat overcast. No baked sunlight, no bloom, no glowing runes. |
| Sorting | Props are y-sorted with Viriato. Nothing may draw a permanent circle, arrow or ground aura under a figure. |
| Collision | Art must fit the authored blocked footprint. Do not enlarge a prop over a walkable route. |
| Transparency | PNG with straight alpha; nearest-neighbour filtering. |
| Text | No text, runes, symbols or invented script on the art. |

## Asset list, in priority order

1. **Ruin roundhouse set** — four damaged variants: low stone wall, broken doorway, collapsed roof beams, one almost
   standing. Anchor base centre, 3 × 3 tiles, 48 × 48 to 64 × 64 px.
2. **Collapsed footing** — roofless ring of masonry with two or three gaps and a swept floor. 3 × 3 tiles.
3. **Dry-stone wall course set** — straight, corner, end and gap pieces, with loose rubble at the base. Wall segments
   are 34 px long in the export; send a small modular set.
4. **Ruined gate** — two weathered posts, a fallen lintel, worn threshold stone. Two rotations are used.
5. **Ruined watchtower base** — stone stump only, broken top, no standing timber, clear sightline. About 2 × 2 tiles.
6. **Cold hearth** — flat stones, ash pit, charred earth, no flame and no embers. About 2 × 2 tiles.
7. **Empty granary and forge traces** — raised swept floor, a few grains in cracks; cold slag, broken hammer, blackened
   stone. Small ground pieces, 1 × 2 tiles.
8. **Abandoned cart** — one wheel, cracked axle, abandoned load. 1 × 2 tiles.
9. **Cairn** — loose stones piled with care, no grave goods. 1 × 1 tile.
10. **Overgrown orchard and cleft rocks** — old unpruned fruit trees and a narrow rock cut. Existing trees are close;
    final art only needs the orchard's worn, unkempt character.
11. **Path wear** — optional worn edges and mud for the south causeway, west track and east postern.
12. **Rain and overcast variants** — one grading that keeps the settlement readable at 1.35× to 2.8× zoom.

## Acceptance

- The place still reads as a coherent settlement from the default zoom, not as scattered props.
- Every discovery point stays reachable on foot; no new blocked tiles.
- The three exit thresholds stay visible as worn stones, not as portals.
- Viriato stays readable against the ground at 32 px in rain.
- The scene passes `tools/test_oxthraca_exploration.gd` unchanged.
- No permanent marker, glow, fantasy effect or second renderer is added.

## Coordination

Astra reviews this brief and returns a per-asset size sheet before production. Until then, the provisional art stays in
the branch and is labelled as such in `metadata.art_status`. This branch does not merge to `main` without the art
review and the maintainer's approval.
