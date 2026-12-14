# World data format V3 — for Astra (visuals) and Freebuff (data)

What the 80×52 km world is made of and what the simulation exposes for drawing. This is **documentation only**:
neither Astra nor Freebuff has reviewed it yet. Everything here can be read without touching simulation code.

## Region (`data/campaign/region.json`)

Built by `tools/build_region_v3.py`. The script is deterministic: run it again for the same file. `--check` prints
the map without writing it. Do not edit the rows by hand: change the script and run it.

| Field | Meaning |
|---|---|
| `width`, `height`, `km_per_cell` | 80, 52, 1 |
| `rows` | 52 strings of 80 characters; `legend` maps each character to a terrain |
| `legend` | `.` plain, `=` road, `:` track, `f` forest, `h` hills, `M` mountain, `~` river, `o` ford, `b` bridge, `r` refuge |
| `sites[]` | `{id, kind, cell [x, y], name}` |
| `routes` | Roman patrol rounds: id → list of cells |
| `hidden_paths[]` | `{id, kind, cells}`, kind `track`, `pass` or `shallows`. Drawn as their base terrain until found (`state.intel.paths`) |
| `company_start` | `[8, 10]` |

The north-west quarter (`x < 40`, `y < 26`) is the V2 valley. It is unchanged except for 11 cells where new roads
and tracks leave it (`tests/campaign/fixtures/region_v2_rows.json` holds the V2 rows).

**Site kinds.** V2: `village`, `castro`, `fort`, `depot`, `refuge`. New in V3: `ruin` (Oxthraca, Anta), `sacred`
(Cabeço das Ofertas, Berrões), `cave` (Cova da Loba), `abandoned` (Vale Ermo). The provisional map draws each new
kind with a simple glyph (`MapView._draw_sites`). A searched place gets a ring.

**Terrain kinds** (`world_rules.terrain`) also hold `pass` and `shallows`, for hidden paths once found.

## Places (`world_rules.places`)

`{era, hours, needs?, attention?, finds[]}` for every place that can be searched or entered. See
`contracts/location_visit.v1.md` for the finds and `docs/HISTORICAL-SOURCES-V3.md` for `era`. Text:
`strings.json` `place.<id>` (one line) and `era.<era>`.

## Actions beside a site (`Interactions`)

`Interactions.available(state, ctx, site_id)` returns, in display order:

```json
[{"id": "recruit", "icon": "spear", "enabled": true, "why": ""},
 {"id": "treat", "icon": "herb", "enabled": false, "why": "no_wounded"},
 {"id": "leave", "icon": "path", "enabled": true, "why": ""}]
```

`Interactions.run(state, ctx, site_id, action_id)` performs one action and returns `{ok, why, …}`. The panel runs
nothing else.

| Action | Icon | Where | Does |
|---|---|---|---|
| `recruit` | spear | village, castro | Recruits 2 (existing rule) |
| `trade` | grain | village, castro | Buys 5 food |
| `smith` | anvil | profile has `smith` (Fonte) | Buys the next piece; price = value × `services.smith_markup` |
| `treat` | herb | village, castro | `services.treat_silver`; every wounded warrior gets +`treat_heal` |
| `ask` | ear | village, castro | `services.ask_silver`; one more rumour, once a day |
| `help` | hand | village, castro | Works `help_hours`; +`help_trust` trust, once a day |
| `rest` | fire | a haven settlement | Rest (faster recovery) |
| `enter` | door | village, castro | Disabled (`scene_later`) until a `local_scene` exists |
| `scout` | eye | fort | Existing scouting, from `company.scout_km` |
| `free` | chain | fort with a place (Castra Hiberna) | Location visit, only at night |
| `shelter` | cave | refuge, cave | Rest |
| `investigate` | eye | ruin, sacred, cave, abandoned, refuge with a place | Location visit |
| `leave` | path | always | Closes the panel |

`why` codes (text: `strings.json` `why.<code>`): `busy`, `too_far`, `refuses` (a village that works with Rome),
`no_silver`, `no_wounded`, `asked`, `helped`, `no_recruits` and the other recruit-limit reasons, `no_spare`,
`searched`, `needs_night`, `unknown`, `scene_later`.

Labels: `act.<id>` (one or two English words); tooltip `act.tip.<id>`. The provisional panel is
`scripts/campaign/view/site_actions.gd`, with icons drawn from 10×8 masks in `action_icons.gd`. **Astra owns the
final look.** Replace those two files; the rules stay in `Interactions`.

## Atmosphere (`Atmosphere.cues`)

`Atmosphere.cues(state, ctx)` is a pure reading of the state, recomputed each frame. It returns
`[{kind, pos: [x, y] in km, intensity: 0–1, ref}]`, only on ground the band has explored. The company's own cues
are always returned.

| Kind | When | `ref` |
|---|---|---|
| `smoke` | raid underway (1.0), raid waiting (0.5), punished (0.3) | settlement id |
| `burned` | punished settlement; abandoned places | settlement or site id |
| `abandoned_fields` | hungry settlement; abandoned places | id |
| `refugees` | families walking from a punished village to the nearest free one | id of the place they left |
| `search_patrol` | a known party hunting or investigating, seen in the last 12 h | party id |
| `battle_trace` | where a fight was closed, for `atmosphere.battle_hours` | encounter id |
| `missing_travellers` | Rome at `castigo` or worse: empty roads by the known forts | fort id |
| `exhausted_company` | company fatigue ≥ `atmosphere.exhausted_fatigue` | `company` |
| `guerrilla_camp` | the company resting in a haven | `company` |

Refugees are the only simulated cue (`state.refugees`). They move at `refugee_speed_kmh` and, on arrival, add their
families to the other village. The provisional drawing is `MapView._draw_cues`.

## Company state Astra may show

`company.fatigue` (0–100: marching tires, resting recovers, a haven recovers faster) and
`Company.travel_factor(state, ctx)` (pace × size × fatigue × load).

## Strings

New V3 text is **English only**: `pt` falls back to `en` key by key (`Strings.t`). The pt-PT catalogue still has
every V2 string. Translating the new keys is postponed by the brief.
