# `sentinel.encounter.result` v1

What a `TacticalProvider` returns. `Encounters.apply` validates it against the pending request and changes the world
**once**: it records a receipt under `encounter_id`, and any later result for that id (or a stale one) is refused with
nothing changed, also across save and load. Example: `samples/result.json`.

| Field | Type | Rule |
|---|---|---|
| `contract`, `contract_version` | `"sentinel.encounter.result"`, `1` | Else `contract`. |
| `campaign_id`, `encounter_id`, `snapshot_revision` | echo of the request | Else `wrong_encounter` / `stale_revision`; an id already closed is `already_applied`. |
| `provider` | `{id, version, is_test_adapter}` | The test adapter writes `is_test_adapter: true`. |
| `outcome` | `vitoria` \| `derrota` \| `retirada` \| `escapou` | Else `outcome`. (`tempo` from M3 maps to `escapou` on the provider side.) |
| `elapsed` | `{tactical_seconds, world_hours}` | World hours the company is busy after the fight. |
| `warriors[]` | `{id, status: fit\|wounded\|dead, health_after, xp_gained}` | Exactly the request's warriors, each once. Else `warrior_count` / `warrior:<id>`. |
| `roman_groups[]` | `{id, dead, fled, alive_on_field}` | Exactly the request's groups; `dead + fled + alive_on_field = men` (conservation). |
| `cargo` | `{disposition: captured\|escaped\|none}` | Captured convoy cargo goes to the company; the fort goes without. |
| `loot[]` | `{kind}` | Item kinds from `world_rules.json` items. |
| `objective_evidence[]` | `{code, met}` | Informative. |

## What the world does with it (`Encounters.apply`)

- Warriors: health, XP and promotions; the dead are removed, remembered by name in `company.fallen` and mourned by their
  village (trust −3, from `communities.js` `DEATH_TRUST`); morale moves with the outcome.
- Romans: only the survivors stay with the party, and a beaten party returns to its fort. A party with no one left
  becomes inactive: a patrol re-forms at its fort days later, and a convoy is rebuilt at the road head. On our defeat
  the company falls back.
- Captured convoy cargo (food, silver, items) goes to the company and the fort keeps waiting for supplies. Loot, fame
  and Rome's attention follow. A defended village is freed from its raid: trust rises, fear falls and volunteers come
  forward.
- The receipt keeps `outcome`, `provider`, `consequences`, `at` (the map keeps a mark there), `applied_revision`.

Withdrawing (`Encounters.withdraw`) closes the encounter with the same kind of receipt (`outcome: "withdrawn"`).
