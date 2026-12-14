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
