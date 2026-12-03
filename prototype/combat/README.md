# SENTINEL — Combat Prototype (melee)

Standalone melee combat prototype for the Sentinel tactical RPG, prepared for future integration into Godot and Tribola.

- Branch: `prototype/combat-system-v1`
- Scope: isolated duel prototype. No changes to the campaign, Tribola, Character Labs or production assets.

## What the prototype covers

| Requirement | Status |
| --- | --- |
| Attacks and recovery timings | Windup → release → strike → recovery, stamina cost, full charge multiplier, feint, overhold |
| Weapon reach | Blade arc sweep (`src/swing.js`) — hits inside reach, misses beyond |
| Shield blocking | Shield arc, sword parry, guard break on stamina exhaustion, shield wear, passive guard |
| Health and damage | HP per kind, damage multipliers, death at zero HP, hit application |
| Sword vs spear differences | Javelin throws (strength/power curve), shield stick on blocked javelins, melee fallback |
| Individual combat AI | Reuses pure `src/ai.js` duel decisions (approach / circle / attack:<dir> / block / feint) |
| Distance handling | Attack range (REACH), approach/retreat decisions |
| Soldier overlap avoidance | Positional separation between living fighters |

## Scenarios

1. **Roman vs Lusitanian with spear** — javelin exchange: throws, shield stick, javelin consumption.
2. **Roman vs Lusitanian with sword** — close range melee duel: resolved blows, damage, death.
3. **Five roman legionaries vs five lusitanian swordsmen** — melee brawl with casualties.

## Balance (provisional and configurable)

```js
createProtoBattle({ fighters, balance, rng })
// balance defaults: BALANCE_DEFAULTS
```

- HP: roman 100, lusitano 90, velite 65, centurion 460, player 100.
- Damage: melee roman 13 / lusitano 12, javelin lusitano 14.
- Speeds: roman 3.9, lusitano 3.7, velite 3.7, centurion 4.4, player 3.4.

All values are provisional and can be overridden per battle.

## Run

```sh
node --test prototype/combat/combat-proto.test.mjs
python -m http.server 8000
# open http://localhost:8000/prototype/combat/demo.html
```

## Layout

- `prototype/combat/combat-proto.mjs` — pure prototype engine (reuses `src/combat.js`, `src/swing.js`, `src/ai.js`, `src/damage.js`, `src/missiles.js`).
- `prototype/combat/combat-proto.test.mjs` — automated tests (15 passing).
- `prototype/combat/demo.mjs` — demo input driver (presentation only).
- `prototype/combat/demo.html` — minimal playable demo UI (attack / block / reset).
