# Open world ↔ battle: the canonical contract (V0.3)

Three deliveries spoke of "version 1" and meant different things. This page is the comparison that was made before
anything was joined, the contract that was chosen, and every adapter that exists because the two sides do not agree.

## What was compared

| | Open world (Claude Desktop, `9d1dc4a`) | Tactical battle (Antigravity, `22c5597`) |
|---|---|---|
| Result schema | `sentinel.encounter.result` **v1**, validated and applied once by `Encounters.apply` | `sentinel.encounter_result.v1` (underscore): a tally for the battle's end screen. **A different schema that also says "v1".** |
| Request | `sentinel.encounter.request` v1: campaign id, `enc-0001`, snapshot revision, seed, type, initiative, weather, site patch, sides, objectives, conditions | none: a scenario id (`convoy_ambush`…) picked from a menu |
| Encounter id | `enc-0001`, monotonic per campaign | scenario id = a *map kind*, not an encounter |
| Types | `assalto-coluna`, `defesa-aldeia`, `emboscada`, `campo-aberto` | `convoy_ambush`, `village_defense`, `outpost_raid` |
| Warriors | `w001`…, name, archetype (`chefe espadeiro lanceiro fundeiro batedor`), health 0–100, xp, rank, equipment ids | fixed **25**, ids 1–25, names from a fixed list, five fixed squads of five |
| Groups | `g1 g2 g3`, organised by the player | Wolves, Bears, Lynx, Hawks, Stags |
| Romans | `r1` legionaries + `r2` velites, a head count (6–24) | 6 fixed groups, 50 men, officers, 2 carts |
| Units | km and hours | pixels and seconds |
| Time | world hours; `max_minutes: 30` | 105–210 s limit per scenario |
| Health | 0–100 persistent, `fit` below 50 = wounded | `hp` by role, restarts full |
| Outcomes | `vitoria derrota retirada escapou` | `decisive_victory victory partial withdrawal defeat` |
| XP | `fight 8 + victory 6 + survive_wounded 2` (ranks at 20 and 60) | `25 + 30/kill + damage/18 + 20 extracted…` |
| Loot | item kinds from `world_rules.json` (`gladius scutum pilum cota`) | counts: gladii, scuta, pila, iron mail, **helmets** |
| Cargo | food + silver + items, all or nothing | provision *loads* (3 per cart) |
| Reputation | the world computes fame and Rome's attention itself | `clan_renown`, `roman_heat` |
| Objectives | codes (`capture-cargo`, `save-settlement`, `destroy-party`, `break-enemy`) | implicit in the scenario |
| Prisoner raid (`outpost_raid`) | **no counterpart**: no such encounter, no prisoners, no fort assault | exists |

## The decision

**The canonical contract is the campaign's: `sentinel.encounter.request` / `sentinel.encounter.result`, `contract_version` 1.**
The world owns persistent state (identities, wounds, the dead, inventory, time, receipts), so the battle adapts to it, not
the other way round. It is already idempotent (receipts per encounter id), revision-checked and covered by 24 tests.
The tactical engine's own result stays what it is: telemetry for its end screen. Nothing downstream reads it.

One additive, optional field was needed and stays version 1 (an absent field means "all", as before):

- `result.cargo.share` (0..1): the part of a convoy's cargo the battle actually carried off. A battle that saved 2 of 6
  loads brings home a third of the food, silver and items, not all or nothing. Validated (`cargo_share`).
- `result.telemetry`, `result.warriors[].kills`, `damage_dealt`: informative, ignored by the world.
- `request.battlefield` (V0.6): `{id, scenario, wanted}`, the authored map the encounter asks for. Absent (old saves,
  older requests) means O Vau. Chosen from `world_rules.battlefields`; only a `playable` map is chosen, a matching
  `pending` one is named in `wanted`. Providers that know only O Vau ignore it. See `docs/BATTLEFIELD-CONTRACT-V06.md`.

If the campaign owner prefers another shape, only `scripts/bridge/` changes: neither simulation knows the other.

## The adapters (`scripts/bridge/`)

**Request → battle** (`BattleRequestAdapter`)

- the company's fit warriors become the Lusitanian soldiers **one for one** (`warrior_id`, name, health→hp), in the player's groups;
  never a fixed roster. The look (one of four modular faces) follows the warrior's id, so he is recognisable in every battle.
- archetype → sim role: `chefe→viriato`, `espadeiro`, `lanceiro`, `fundeiro`, `batedor→lanceiro` (no javelin skirmisher in the tactical roster).
- Romans: `r1`/`r2` head counts are distributed over the scenario's groups by largest remainder; the officer appears only in columns of 12+ men.
- type → scenario: `assalto-coluna`→ road convoy (1 cart if food+silver < 60, else 2; 3 loads per cart),
  `defesa-aldeia`→ Castro da Serra with its waves filled to the request's size, `emboscada`→ the road with a patrol and no carts,
  `campo-aberto`→ the same road, no preparation.
- initiative → preparation: `prepared`, `player` and every village defence get the preparation phase; `roman` and `meeting` start at once.
- weather and clock → sky: night → night, rain → rain, else day.
- Not used by the battle: `site.patch` (the battlefield is the Eagles' Road, always), equipment (the tactical profiles ignore it), `max_minutes`.

**Battle → result** (`BattleResultAdapter`)

- one row per request warrior: `dead` if the soldier fell, else `fit`/`wounded` from the remaining hp against the world's own threshold,
  `health_after` from hp, and XP from the **world's** rules (`fight`, `victory`, `survive_wounded`), not the tactical formula.
- Romans: dead / fled (their group routed) / still on the field, summing to the request's men per group (conservation).
- outcome: `decisive_victory`, `victory` → `vitoria`; `defeat` → `derrota`; `partial`, `withdrawal` → `retirada`
  (`escapou` when a convoy slipped through and nothing was taken).
- loot: the tactical tally converted to world item kinds, at most one item per dead Roman; helmets have no item in the world and are dropped.
- time: 2 world hours after a victory, 1 otherwise (the test adapter's values).
- reputation (`clan_renown`, `roman_heat`) is **not** passed on: the world derives fame and Rome's attention from the outcome, and counting both would double it.

## What is not connected, and why

- **Outpost raid** (prisoners, arms caches, relief column) is playable only from the tactical practice scene
  (`scenes/tactical_practice.tscn`). The world has no encounter type for it, no fort assault, no prisoners and no consequence
  for a fort. It needs a new encounter type, objective codes and fort consequences on the campaign side. It is not faked here.
- `Roman initiative` does not change where the Lusitanians start.
- Equipment, rank and traits do not yet change a warrior's stats in battle (rank and gear are used by the world's own strength estimates only).
- Wounded warriors stay behind (the world already excludes them from the request).

## Persistence and recovery

- The frozen request is autosaved the moment contact happens, before anyone fights. A crash in the battle resumes at the encounter card;
  the same request gives the same battle for the same inputs.
- The result is applied the instant the fighting ends and autosaved; the aftermath screen is only a report.
  Applying is idempotent per encounter id and survives save/load.
- Saves are written to a temp file, validated, and renamed; the previous good save is kept as `.bak` and read back if the newest is corrupt.
- A battle is not saved mid-fight: closing the game during a fight means fighting that encounter again.
