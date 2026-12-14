# Sentinel — Open World Experience V2

Branch `feature/sentinel-world-experience-v2`, from the integrated V0.3 (`f98276f`). Design record:
`design/quick-specs/world-experience-v2-2026-12-14.md`. Same simulation, same encounter contract, same saves, same
battle: no new map or combat engine, no separate prototype.

## What a player sees now

- **Exploration (P1).** The map starts with Vau and Mata Escura known. Ribeira, Souto, the forts and the road head
  are rumoured (a "?" with no state). Penedo and the refuges are unknown until the band sees them or is told.
  Friendly villages give rumours when the band arrives (patrol rounds, a convoy and what it carries, a threatened
  village, a place, a fort's state, a hidden way). A friendly village may share a secret: Ribeira the Penhas Negras
  refuge, Vau the shallows, Souto the goat track to the Lapa, Penedo three young men. Romans leave traces: cart ruts
  (fresh ones reveal the convoy), camp ashes (reveal the round), deserters' tracks from a hungry fort, burnt thatch.
  Each fort sends a collector for a village's tribute every 10 days. Catching the collector on its way home is a
  convoy assault, and the village gets its food back and trusts the band more.
- **Settlement identity (P2).** Each village shows its trade, chief, role, needs, the warriors it gives, whether
  food is cheap or dear, and whether it is a haven. Profiles live in `world_rules.json` (`settlement_profiles`,
  `fort_profiles`). Every profile has a `local_scene` field, empty for now: when Astra's local maps exist, a non-empty
  value shows an "Enter" button and `game_root` receives `enter` (today it only shows a toast).
- **Company (P3).** Tab opens the company as cards in group columns, with the O Vau modular sprites (the look follows
  the warrior's id, as in battle): rank pips, health, morale and XP bars, specialty and trait, equipment chips (Roman
  gear in gold), wounded cards in red. Drag a card onto another column, or press its G button, to regroup. Filters:
  all, wounded, recruits. Above 24 warriors the cards shrink to one line each (shot 12: 35 warriors).
- **After a fight (P4).** A strip at the top lists what changed: outcome, food and silver, spoils grouped by kind,
  who fell, who was promoted, villages saved, tribute recovered, posture changes, new volunteers, fame, Rome's mood,
  new rumours. It fades after 10 s, a click closes it, and it re-translates if the language changes. It is
  not a modal.
- **Pacing (P5).** See `docs/PACING-V2.md`.

## Validation (this branch)

| Suite | Result |
|---|---|
| `tests/campaign/run_tests.gd` | **39 / 39** (24 earlier + 15 V2) |
| `tools/test_open_world_v03.gd` | **57 / 57** |
| `tools/test_integration_2d.gd` | **23 / 23** |
| `tools/test_sentinel_v2.gd` | **17 / 17** |
| `tools/test_sentinel_2d.gd` | **30 / 31**: the failure "Group moves, reorganizes on arrival, and settles to Hold" is pre-existing (`docs/VALIDATION-V0.3.md`); the combat it covers is Antigravity's |

The V2 tests are in `tests/campaign/world_experience_test.gd`. They cover discovery, hidden paths (and that Romans
never use them), rumours (real targets, expiry, no repeats), ruts and ashes, tribute taken and recovered, profile
prices and recruits, the strip, every chronicle line in both languages, the V0.3 save fixture
(`fixtures/save_v03.json`, written by `f98276f`: everything stays known, 4 receipts, identical after reload), and
three pacing guards. Two regression tests were watched failing against the unfixed code: empty convoy and sighting
cap. The runner now fails a suite that does not compile; before, such a suite vanished from the count.

Screenshots: `production/qa/evidence/world-experience-v2/` (`--shots` tour, seed 147, `--test-adapter`). Shot 12
adds 22 warriors by script, only to show the compact layout.

## Compatibility

- **Encounter contract v1 unchanged.** A tribute patrol's cargo uses the existing `sides[1].cargo` (note added in
  `contracts/encounter_request.v1.md`).
- **Saves.** Same `sentinel.world.save` v1. New state is optional: `Exploration.upgrade` fills it on load, and an old
  save keeps every site known.
- **Determinism.** New random draws (rumours, messengers, manifests, tribute targets) use the state's seeded stream.
  The determinism and reload tests pass.

## Coordination

- **OpenCode, equipment and progression.** No OpenCode work on equipment or progression for the 2D world was found:
  `origin/open-code` holds old JavaScript, unrelated to this world. The panel reads only the existing data, so
  OpenCode can extend it without touching the view:
  - `company.warriors[]`: `{id "w007", name, archetype, origin, xp, health 0–100, morale 0–100, trait, group,
    equipment{weapon, shield, armor} → item ids, joined_day}`;
  - `company.items[]`: `{id, kind}`;
  - `world_rules.json`: `items` `{slot, power, value, roman}`, `xp.ranks` `[{id, xp, power}]`, `archetypes`,
    `traits`;
  - new item kinds need `item.<kind>` strings in `data/campaign/strings.json`. A new archetype needs an entry in
    `CompanyPanel.ROLE` (its sprite row).

  This is not an agreed contract: OpenCode has not seen it.
- **Astra.** All drawing stays provisional and labelled. The panel reuses the O Vau people sheets through `VauArt`
  without changing them. Local scenes are only a hook.
- **Antigravity.** Combat untouched. A tribute collector is fought through the existing convoy-assault path.
- **Claude Terminal.** Final integration: this branch, not merged.
