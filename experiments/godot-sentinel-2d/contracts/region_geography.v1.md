# Regional geography contract v1 (campaign ↔ regional map)

For coordination with Astra's regional geography and Oxthraca art. It covers what the campaign simulation reads from
the map, so new geography and art can land without breaking saves, encounters or the journey. It does not decide how
the map looks.

## Ownership

| Who | Owns |
|---|---|
| Astra | How the region looks: ground painting, relief, rivers drawn within their cells, landmarks, site art, Oxthraca art, the place panel's look. Authoring the new geography. |
| Claude (campaign) | `data/campaign/region.json` as simulation data, `world_rules.json`, encounters, battlefields, saves and their migrations, the journey tests. |

A change to the drawing alone (`scripts/campaign/view/*`, `scripts/world/*` art, sprites) needs nothing from this
contract. A change to the cells, places, roads or start does: it comes as data plus a note, and Claude makes the
simulation follow it.

## What the simulation reads (`data/campaign/region.json`, built by `tools/build_region_v6.py`)

| Field | Used for |
|---|---|
| `width`, `height`, `km_per_cell` (160 × 104, 1 km) | the world grid, travel, vision, the save version |
| `rows` with `legend` (`.` plain, `=` road, `:` track, `f` forest, `h` hills, `M` mountain, `~` river, `o` ford, `b` bridge, `r` refuge) | movement cost, cover, sight (`world_rules.terrain`), ambush (`near_road`, cover ≥ 0.2), the battlefield |
| `sites[]`: `id`, `kind`, `cell`, `history.category` | places, panels, rumours, discoveries, receipts, Oxthraca's scene |
| `routes{}` | Roman patrol rounds (named in `world_rules.patrols`) |
| `company_start` | a new campaign |
| `hidden_paths[]` | secrets revealed by rumours |

## Invariants

1. **Site ids are save keys.** Saves store exploration, discoveries, receipts and visits by site id. Never rename or
   remove an id; move a site by changing its `cell`, and say so.
2. **Kinds keep their meaning.** The battlefield depends on the kind of the company's cell: `hills` or `mountain`, in
   an ambush or open-field fight, gives the Mountain Pass (`world_rules.battlefields`). Anything else gives O Vau.
   Renaming kinds, or adding new ones, needs an entry in `world_rules.terrain` first.
3. **Roads and tracks connect.** Patrols and convoys walk `routes` along roads; fords and bridges sit on river cells.
4. **Every site is reachable from `company_start`** (tested in `world_v06_test.gd`).
5. **Grid size or a cell-for-cell remap means a new save version.** Version 3 is today's 160 × 104 world. A new grid
   needs `WorldUpgrade.to_v4` that keeps each place where it was, as V0.6 did for the 80 × 52 world.
6. **The site name `oxthraca`** is the playable visit, and is reserved for the pending `oxthraca_ruins` battlefield.

## Gates before a new geography is merged

- Campaign suite (`tests/campaign/run_tests.gd`), above all `world_v06_test.gd`.
- `tools/journey_v07.gd -- --seed=49` (O Vau route) and `-- --seed=49 --route=pass` (Mountain Pass route).
  The pass route walks to hill cell (26, 13) above Patrol 3's road. If the hills or that road move, choose a new hill
  cell on a patrol road with cover and update `spot` in `_run_pass`: the route must still reach the pass through play.
- `tools/test_oxthraca_campaign.gd`, `tools/test_landscape.gd`.

## Open points for Astra

- Seed 49's patrols cross hills in only one place, (25–29, 12–15), so the Mountain Pass comes up rarely in normal
  play. If the new geography puts more patrol roads through hills, the pass will be fought more often. That is a design
  choice, not a rule change.
- `art/sentinel-world-identity-v06` (`63168e5`) changes no data or geography; it was not merged in V0.7.1. Its
  renderer hunks for V3 should be reconciled against V3.1's simulator when it is taken.
