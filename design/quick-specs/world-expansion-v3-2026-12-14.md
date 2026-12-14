# Quick Design Spec: World Expansion V3 — Eagles' Road

**Type**: Addition (a set of additions to the open-world campaign)
**System**: Open-world campaign, `experiments/godot-sentinel-2d/scripts/campaign/`
**GDD Reference**: no GDD (workflow minimal). Builds on `world-experience-v2-2026-12-14.md` and does not reimplement
it (rumours, messengers, hidden paths, tribute, traces, company, profiles, the result strip). Owner's V3 brief, P1–P9.
**Date**: 2026-12-14

## Change Summary

The world becomes four times larger (80×52 km). Marching is slower and depends on the column. Places can be searched
once, and what is found changes the campaign. Actions appear beside a site rather than in a sidebar. A visit to a
place goes through a contract that a future local scene can play. The map shows what is happening (smoke, refugees,
search parties, an exhausted column). Same encounter contract v1. The save format moves to version 2, with an
explicit migration from version 1.

## New Rules

### P1 World (`data/campaign/region.json`, built by `tools/build_region_v3.py`)

- 80×52 cells of 1 km. The V2 valley is the north-west quarter, unchanged except for 11 road and track cells.
- 12 new sites:
  - villages: Covão, Fonte, Barca;
  - castro: Erisana;
  - Roman winter camp: Castra Hiberna;
  - refuge: Mons Veneris;
  - cave: Cova da Loba;
  - sacred places: Cabeço das Ofertas, Berrões;
  - ruins: Oxthraca, Anta da Moura;
  - abandoned village: Vale Ermo.
- Terrain: the great river with a bridge and fords; the western river and the eastern river; the Roman road south to
  Castra Hiberna; seven tracks.
- 3 new hidden paths:
  - Tribola, a thicket track through the ridge;
  - the herders' track, a mountain pass;
  - the smugglers' ford, shallows across the great river.
- Rome adds a fort (Castra Hiberna, garrison 36), a convoy and patrol 4 on the `river_watch` round. Tribute only
  reaches villages within `tribute.range_km` of a fort.

### P2 Historical identity

Every place has an `era`: `attested_uncertain`, `attested_type`, `legendary` (unused) or `fictional`. It is shown
on request. Sources and caveats: `experiments/godot-sentinel-2d/docs/HISTORICAL-SOURCES-V3.md`. Oxthraca is a ruin
in the east, found by walking there or from friendly Erisana (its secret).

### P3 Travel

speed = base × terrain × weather × `pace` × size × fatigue × load.

- `pace` is 0.6.
- **Size.** Free up to 14 men, then −1.2% per man, never below 0.7. Roman parties use the same factor, so a small band
  outpaces large columns.
- **Fatigue (0–100).**
  - Marching adds a per-hour amount set by terrain (`fatigue_per_hour`).
  - Stopping removes 3 per hour, a haven 5.
  - Up to −35% speed.
  - Above 70, every warrior loses 3 morale a day. Crossing 70 writes the chronicle line `worn_out`.
- **Load.** Food plus spare gear above 6 per man slows the march by up to 25%.

### P4 Actions beside a site (`Interactions`)

A compact panel opens beside the selected site. Icons and one-word English labels; the "?" shows the place's line
and era. Rules, per kind and state: `docs/WORLD-DATA-FORMAT-V3.md`. New paid services in `world_rules.services`:
treat, ask, help, and the smith at Fonte. A village that works with Rome (`colabora`) gives no services.

### P5 Rewards (`world_rules.places`)

Finds are taken once and remembered (`state.locations.visited`):

- items, food, silver, fame, morale;
- survivors who join;
- a hidden path;
- a site;
- the Roman rounds.

Castra Hiberna's prisoners can only be freed at night, and Rome notices (+8 attention).

### P6 Location contract

`sentinel.location.enter`/`exit` v1 (`experiments/godot-sentinel-2d/contracts/location_visit.v1.md`). Time stops
while a visit is pending. The result applies once, under a receipt. It is played by `AbstractLocationResolver`,
labelled as abstract, until local scenes exist. No new character controller or combat.

### P7 Atmosphere

`Atmosphere.cues` is a pure reading of the state, shown only on explored ground. Refugees are simulated: families from
a punished village walk to the nearest free one and join it.

### Saves

`sentinel.world.save` version 2. `WorldUpgrade.to_v3` migrates a version 1 save and is idempotent:

- the explored mask is laid into the larger map;
- missing settlements, forts and parties are added;
- `locations` is created, and `fatigue` is set to 0;
- the new places start unknown.

## Tuning Knobs (all in `data/campaign/world_rules.json`)

`travel.*` (pace, size, fatigue, load), `services.*`, `places.*`, `atmosphere.*`, `tribute.range_km`,
`forts.castra_hiberna`, `settlement_profiles` (Fonte, Covão, Barca, Erisana).

## Acceptance Criteria

- [x] World ≥ 4× the V2 area; the V2 valley is kept; every site is reachable (`world_expansion_test.gd`).
- [x] Plain march speed between 50% and 70% of V2; size, fatigue and load each slow it.
- [x] Found hidden paths shorten real trips (the smugglers' ford: 27 h → 11 h; the herders' track: −18%), and Rome
      never uses them.
- [x] Actions depend on the place's kind and on the state; each service changes the campaign.
- [x] Oxthraca is discoverable and sourced; every place has an era and a line of text.
- [x] Finds are taken once and survive a reload; an exit result is applied once.
- [x] A version 1 save migrates and plays on deterministically.
- [x] Rumour bonus, haven and secrets are tested.
- [x] A tick of the larger world stays under 2 ms.
- [ ] **Playtest**: is the slower march tense rather than tedious? Do players notice fatigue before men desert? Not
      tested; automated runs only.

## Systems Index

There is no systems index (workflow minimal). This spec is the record.
