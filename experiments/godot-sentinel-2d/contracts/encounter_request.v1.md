# `sentinel.encounter.request` v1

The world freezes this request when the company and a Roman party come into contact (`Encounters.freeze`). Time stops
until a result is applied or the player withdraws. It follows the M3 campaign/tactical contract
(`docs/architecture/m3-campanha-batalha-tatica.md`): one request per contact, a fixed seed, a snapshot revision and
idempotent close. A full example is in `samples/request.json`, produced by the real simulation.

| Field | Type | Meaning |
|---|---|---|
| `contract`, `contract_version` | `"sentinel.encounter.request"`, `1` | Reject anything else. |
| `campaign_id` | string | `sw-<seed>`. |
| `encounter_id` | string | `enc-0001`…, unique within the campaign. |
| `snapshot_revision` | int | World revision when frozen; the result must echo it. |
| `seed` | int | Seed for the tactical battle (drawn from the campaign RNG, so it replays). |
| `ruleset_id` | string | `sentinel-world-v1`. |
| `encounter_type` | `assalto-coluna` \| `defesa-aldeia` \| `emboscada` \| `campo-aberto` | Convoy assault, village defence, our ambush, open meeting. |
| `initiative` | `prepared` \| `player` \| `roman` \| `meeting` | Who chose the fight. `prepared` = our ambush sprung. |
| `world_time` | `{hours, day, hour, date{month, day_of_month, season, year}, night}` | When. |
| `weather` | `{id: clear\|rain\|fog, visibility, ground: dry\|wet}` | Conditions. |
| `site` | `{anchor_km, cell, terrain, patch{radius, legend, rows}, settlement_id, road_near}` | Where: a 7×7 km terrain patch in the region legend, centred on the company. |
| `sides[0]` | Lusitanians | `source{kind:"company"}`, `at_start`, `warriors[]`, `groups[]`, `cargo{food, silver}`. |
| `sides[0].warriors[]` | | `{id, name, archetype, rank, xp, health, morale, trait, group, origin, equipment{slot: {id, kind} \| null}}`. Only fit warriors fight; the wounded stay behind. |
| `sides[0].groups[]` | | `{id: g1\|g2\|g3, warrior_ids[]}` as the player organised them. |
| `sides[1]` | Romans | `source{kind: patrol\|convoy\|praetor, id}`, `at_start`, `groups[{id: r1\|r2, role: legionario\|velite, men}]`, `cargo` (a convoy, or since World Experience V2 a patrol carrying tribute home: `{food, silver, items[]}`; otherwise `null`). |
| `objectives[]` | | `{code: capture-cargo\|save-settlement\|destroy-party\|break-enemy, target_ref{kind, id}}`. |
| `conditions` | | `{withdrawal_allowed, withdrawal_costs, max_minutes}`. |
| `provider_hint` | string | `antigravity.battle_sim_2d`: the intended provider. |

The provider must not read or change campaign state; the request is everything it gets.

## V2 note: tribute collectors (schema unchanged)

Since World Experience V2 a patrol that has collected a village's tribute carries it home as cargo. Contact with it
is an `assalto-coluna`, `sides[1].source.kind` stays `patrol`, and `sides[1].cargo` is filled exactly as for a
convoy. No field was added or renamed: a provider that handles convoy cargo handles this case. Recovering the cargo
adds a `tribute_recovered` consequence on the campaign side only (the result contract does not change).

## V0.9b and V0.9d notes: the praetor's camp (optional fields, version unchanged)

For an `assalto-acampamento` (the praetor's column camped for the night) `sides[1]` may carry two optional fields.
Providers that ignore them behave as before.

- `captives`, `{count, from[], by{}}` (V0.9b; `by` added in the consolidation): men the column holds, by village.
  They come from Rome's persistent record (`state.rome.captives`), filled when a punitive raid ends, and leave it
  when a raid evacuates them, so the same men are never freed twice.
- `arms`, `[kind]` (consolidation): the arms the camp's smithy holds, the column's persistent stock (`p.arms`).
  Recovered arms leave it; only a refit at the column's fort restores it (`raid.armoury`).
- `supply`, `{stores}` (V0.9d): the rations in the camp's stores. This is a share (`logistics.camp_stores_share`) of
  the food the column really carries. A raid result may burn at most this many
  (`telemetry.raid.provisions_destroyed <= stores`, refused as `raid_counts`). Whatever burns is taken off the
  column's stores once, when the result is applied.

### Raid result checks (consolidation)

`telemetry.raid` (`sentinel.raid.result/1`, unchanged) is checked in full before anything is applied, so a refused
result changes nothing: field types, `outcome` and `withdrawal` among the known values, `priority` among the
objectives, the army id, `provisions_destroyed <= supply.stores`, `prisoners.held` equal to the request's count with
`evacuated <= freed <= held` and `not_recovered = held - evacuated`, `losses.lusitanian_dead` equal to the warriors
reported dead, and `equipment_recovered` equal to `loot` kind by kind and within `arms`. Reasons: `raid_shape`,
`raid_outcome`, `raid_priority`, `raid_army`, `raid_counts`, `raid_losses`, `raid_loot`, `raid_rows`.

Also (PR #76 follow-up): every quantity is a whole number of a numeric type (`5` or `5.0`, never `5.5`, `"5"`, `true` or
null); `losses.roman_dead` equals the sum of `roman_groups[].dead`; `outcome = defeat` if and only if
`withdrawal = defeat`, and never alongside a field `vitoria`; a field `derrota` leaves no warrior standing. When the
objective rows carry a `state` (RaidWatch output; earlier bare `id`/`kind` rows are exempt), the rows must agree with the
totals (`provisions_destroyed`, `prisoners.held/freed/evacuated`, `equipment_recovered`), each row's `state` must be
`done` exactly when its quantity is met, and `outcome` must be the one the rows give: `complete` when the priority row is
done, else `partial` when anything was gained, else `none`. Reason for a row that contradicts itself or the totals:
`raid_rows`.
