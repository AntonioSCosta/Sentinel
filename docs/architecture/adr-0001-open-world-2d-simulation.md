# ADR-0001: Open World V1 — deterministic world simulation, replaceable presentation and encounter contract

## Status
Proposed

## Date
2026-12-14

## Last Verified
2026-12-14 (Godot 4.7 stable, headless)

## Decision Makers
Owner's brief of 2026-12-14 (Open World & Resistance Management V1); drafted by Claude Code. Review mode solo: engine-specialist and TD-ADR reviews skipped.

## Summary
The 2D open world (`experiments/godot-sentinel-world/`) is a pure, deterministic simulation over a plain-data state, stepped in fixed ticks. A provisional Godot 2D presentation reads it and sends commands. Battles leave through a versioned encounter contract to a pluggable tactical provider; V1 ships only a labelled test adapter.

## Engine Compatibility
| Item | Value |
|---|---|
| Engine | Godot 4.7 (2D, GDScript) |
| Domain | Core / Scripting, Navigation (grid) |
| APIs used | `AStarGrid2D`, `JSON`, `FileAccess`, `RefCounted` static functions, `Node2D._draw`, `Control` |
| Knowledge risk | MEDIUM (4.7 post-cutoff): checked by running every script headless on 4.7 stable |

## ADR Dependencies
- Depends on: none accepted. Aligns with the proposal `docs/architecture/m3-campanha-batalha-tatica.md` (contract fields, conservation rule, idempotent close).
- Unblocks: integration of Antigravity's tactical engine (`experiments/godot-sentinel-2d/`) as a provider.
- Blocks: nothing.

## Context
### Problem Statement
The game moves to a 2D open world with a living simulation, while combat belongs to another team and art to another. Systems must stay testable, deterministic and separate.

### Constraints
- Same seed, inputs and order: same results (AGENTS.md).
- No second campaign rule set incompatible with `src/campaign/`.
- No second combat system; no definitive art.

### Requirements
Save/load without duplication; rewards applied once; presentation swappable.

## Decision
- **State**: one JSON-safe `Dictionary` (ids are strings, entities in arrays ordered by id). Systems are `static func` scripts in `scripts/sim/` that read and mutate it; no Nodes, signals or wall-clock time in the simulation.
- **Time**: fixed tick of 0.25 game hours. The presentation chooses how many ticks to run per frame (pause, 1×, 2×, 4×) and interpolates nothing into the state.
- **Randomness**: one mulberry32 stream (bit-exact port of `src/campaign/rng.js`), its 32-bit state stored in the save. Each draw happens in a fixed order inside the tick.
- **Rules**: `data/world_rules.json` (new world values) and `data/campaign_rules.json`, exported from `src/campaign/` by `tools/export-world-rules.mjs` so the two campaigns share postures, recruit rules, attention bands, calendar and loot.
- **Encounters**: contact freezes `sentinel.encounter.request` v1 and stores it as `pending`. A provider (`resolve(request) -> result`) returns `sentinel.encounter.result` v1. `Encounters.apply` validates identity, revision and conservation, applies consequences, then records a receipt under the encounter id; a second apply is rejected. V1 provider: `TestTacticalAdapter` (`provider.is_test_adapter = true`, shown in the UI).
- **Save**: `{format: "sentinel.world.save", version: 1, state}`; load validates and normalises numbers; the pending encounter and receipts travel with it.

### Key Interfaces
`WorldSim.new_campaign(seed, rules)`, `WorldSim.step(state, ctx, ticks)`, `Commands.*(state, ctx, ...)`, `Encounters.build_request`, `Encounters.apply(state, ctx, result)`, `TacticalProvider.resolve(request)`, `SaveGame.serialize / deserialize`.

## Alternatives Considered
- **Node-based entities with `_process`**: rejected; frame-rate dependent and hard to save deterministically.
- **Run the JS campaign inside Godot**: rejected; different time model (daily orders vs continuous world) and no JS runtime in Godot.
- **Call Antigravity's `BattleSim2D` directly**: rejected for V1; its inputs are a fixed authored scenario, and it is their system to adapt to the contract.

## Consequences
### Positive
Deterministic tests, trivially serialisable saves, art and combat can be swapped without touching the simulation.
### Negative
Dictionary access is less type-safe than classes; schema checks live in the save validator and tests.

## Risks
Float/int drift after JSON load (mitigated by normalisation on load and integral counters). The test adapter could be mistaken for real combat (mitigated by labelling in data and UI).

## GDD Requirements Addressed
`design/quick-specs/open-world-resistance-v1-2026-12-14.md`, rules 1–13.

## Performance Implications
Tens of entities, 4 ticks per game hour; negligible.

## Migration Plan
None: new experiment. The legacy JS campaign and saves (`viriato.campaign` v1) are untouched.

## Validation Criteria
Headless tests: RNG parity with JS, determinism across save/load, single application of results, ignore vs defend divergence, acceptance flow.

## Related
`docs/architecture/m3-campanha-batalha-tatica.md`, `docs/architecture/m3-1-emboscada-patrulha.md`.
