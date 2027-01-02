# R9-A and the larger world (R7)

For whoever connects `sentinel.r9a.world_contract/1` (branch `feat/r7b-world-foundation`, `experiments/godot-sentinel-world-r7`, read only here) to the campaign.
Nothing in that prototype was changed, and the two have **not been run together**.

## The boundary

The world says where things are. R9-A says what people think, ask and promise. Relationships are keyed by a community's id and never by a place on the map, so moving a village changes no friendship.

## What R9-A needs from a world

| R9-A reads | From the contract | Notes |
| --- | --- | --- |
| `state.settlements[].id` | `settlement_id` | any string that is stable. It becomes part of `band_<id>` |
| `families`, youth rate | `population.families`, `youth_rate` | the ceiling on recruits and warbands |
| `Settlements.identity`: chief, temper, office, `youthRate`, `foodReserve` | `production.office` | the contract does not pass on chief, temper or winter reserve, but all twelve communities of `beira_herminia_v1` already have an entry, by the same id, in `campaign_rules.json` or `world_rules.json › settlement_identity`. A thirteenth needs one |
| `ctx.region.site_pos(id)` | `location_km` | straight-line distance decides word (6 km), talk (14 km) and guards (14 km) |
| `ctx.region.path(...)` | `WorldNavigator` | used only when a warband is sent |
| `Exploration.knows(state, id)` | `discovery_state` | unknown communities never ask, and are not in the network |
| `state.romans`, `state.bands` | `world_entity_references` | ids kept as they are. A bandit band must record whom it `robbed` |
| `state.rome.last_sighting`, `captives` | not in the contract | campaign state, already there |
| `rules.war.road_post` | not in the contract | one spot today. A large world needs one to a route: `strategic_locations` or `convoys[].from/to` would give them. Without it, warbands are not offered the road |

## What R9-A gives back

- `Resistance.network(state, ctx)`: an array of plain dictionaries, one to each known community (see `profile`).
- `Resistance.stance`, `pressure`, `heard`, `ask_of`, `answers`, `favours`, `act`.
- `Warbands.all`, `orders`, `order`. Each warband has `pos` in kilometres, for drawing.

All are static, need no scene and use no dice.

## Order in each step

`Rome.tick`, `Warbands.tick`, …, `Exploration.tick`, `Resistance.tick`. At midnight: `War.day`, `Warbands.day`, …, `Trade.day`, `Resistance.day` last, so that people speak of the day as it ended.

## At scale

Tested with the 24 communities of the older large region and, for speed, with copies up to 96. The limit of three open requests is for the whole region: with twelve communities or more
it may need to be by subregion. `baseline_roman_control` is not read; if it should matter, it belongs in the starting trust and fear, not in a new rule.

To do before the two are joined:

1. road posts by route;
2. compare chiefs, families and youth rates in `settlements_catalogue.json` with the campaign's own entries: both files hold them today, and only one should;
3. decide what R2's scenario (three oaths, `War.IDS`) becomes in a region of twelve;
4. travel time instead of straight lines for messengers, if the mountains should slow the news.
