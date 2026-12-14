# Quick Design Spec: Open World & Resistance Management V1

**Type**: New Small System (at the upper bound of quick-spec scope: one region, no diplomacy, no multi-region economy)
**Scope**: One explorable 2D region in Godot where Viriato's company travels freely in a world that keeps running. Combat is not simulated here: encounters leave through a versioned contract to the tactical engine (Antigravity).
**Date**: 2026-12-14
**GDD Reference**: none on this branch. The design record is the owner's brief of 2026-12-14 plus the JS campaign rules in `src/campaign/` (reused, see Reuse).
**Estimated Implementation**: 3–4 days

## Overview

The player leads a company (Viriato and about 12 named warriors) across a hand-authored region of the Montes Hermínios in 147 BC. Villages produce food and hold opinions of Viriato; two Roman forts eat supplies brought by convoys and send patrols; Rome watches, punishes and hunts. Time runs continuously (pause and three speeds). Anything the player meets on the map is a simulated entity with a state and a goal. When the company and a Roman party come into contact, the world pauses and an encounter request is frozen; its result changes the world once.

## Core Rules

1. **Time.** Fixed simulation tick of 0.25 game hours. Day 0 is 1 March 147 BC (calendar and seasons from `src/campaign/clock.js`). Speeds: pause, 1×, 2×, 4× (game hours per real second in data).
2. **Terrain.** Region grid of 1 km cells: plain, road, forest, hills, mountain, river, ford, bridge, refuge. Each terrain sets travel speed, cover (how hard it is to be seen inside it) and sight bonus. Rivers are crossed only at fords and bridges.
3. **Company movement.** Click a destination or an entity: the company paths over the grid (A*) and travels at the speed of its terrain, slowed when warriors are wounded. Following an entity re-paths each hour.
4. **Visibility.** The company sees `sight + terrain bonus` km; things inside cover are seen at half that range. Roman parties out of sight leave a last-known marker. Romans see the company the same way; being seen raises Rome's attention and draws patrols.
5. **Settlements** (3 villages + 1 allied castro, identities from `communities.js`): families, food reserve, youth, trust, fear, posture (`postureFor` with hysteresis), situation. They produce food daily by season and office, eat one unit per family per ten days of reserve, and sell surplus.
6. **Forts** (2): garrison, food stock, daily consumption. Below a threshold a fort requests a convoy; a starving fort loses men and sends harsher patrols.
7. **Convoys** (2 in circulation): carry food, silver and equipment from the depot on the road at the region's edge to a fort, escorted. A captured convoy never arrives: the fort's stock falls.
8. **Patrols** (3): route along waypoints; switch goal to investigate a sighting, pursue the company, escort, or punish a village. Return to their fort to rest.
9. **Threats.** Rome's attention bands (`rome.js`: rotina, vigilância, castigo, pretor) choose its strategy. From vigilância, convoys get more escort; from castigo, a patrol is sent to punish a village that helped Viriato recently; at pretor, a hunting column tracks the last sighting. A punished village, if nobody intervenes, loses food and families, its fear rises and its posture falls; defending it raises trust.
10. **Company.** Each warrior: persistent id, name (`captains-data.js` NAMES), archetype (espadeiro, lanceiro, fundeiro, batedor), XP and rank (recruta, guerreiro, veterano), health, equipment (weapon, shield, armour items), morale, one trait with a world effect. Food per day from `foodPerDay` (1 unit per 12 men). Wounded warriors heal daily, faster resting, fastest in a refuge or a friendly village. Hunger lowers morale and health. Very low morale makes a warrior leave.
11. **Interactions** (contextual, at the place): visit, recruit (`recruitLimit` by posture, youth and spare weapons), buy and sell food for silver (price by posture and scarcity), rest, give food to a hungry village, defend a threatened village, intercept a convoy, prepare an ambush on a road (hidden; Romans passing in range trigger an ambush with initiative), scout a fort (hours in range reveal garrison, stock and next convoy), withdraw from contact into cover.
12. **Encounter contract.** Contact freezes `sentinel.encounter.request` v1 (type, participants with warriors and equipment, Roman groups, terrain patch, weather, cargo, objectives, seed). A provider returns `sentinel.encounter.result` v1 (survivors, dead and wounded, loot, XP, outcome, elapsed time, objective evidence). The campaign validates conservation and applies consequences once, keyed by encounter id, and records a receipt with the world consequences. In V1 the provider is `TestTacticalAdapter`, labelled as such in data and in the UI.
13. **Persistence.** Versioned save of the full state, including RNG state, revision, pending encounter and receipts. Loading never re-applies a result.

## Tuning Knobs

All in `experiments/godot-sentinel-world/data/world_rules.json`; reused campaign values in `data/campaign_rules.json` (exported from `src/campaign/` by `tools/export-world-rules.mjs`).

| Knob | Default | Range | Category | Rationale |
|------|---------|-------|----------|-----------|
| tick_hours | 0.25 | 0.1–1 | gate | fine enough for contact detection at march speed |
| speeds (h/s) | 0, 0.5, 1.5, 4 | — | feel | a day passes in 48 s at 1× |
| company base speed (km/h) | 4 | 3–5 | feel | foot march, crossing the region takes about a day |
| sight base (km) | 4 | 2–6 | curve | sees two to three cells ahead of travel |
| contact radius (km) | 0.6 | 0.3–1 | gate | |
| fort convoy threshold (days of food) | 6 | 3–10 | curve | |
| attention decay / day | 0.5 | 0–2 | curve | from `rome.js` (1 point per 2 days) |
| heal / day (camp, rest, refuge) | 4, 8, 14 | — | curve | |

## Reuse

Postures and hysteresis, recruit rule, levy trust cost, village identities, production by office and season, attention gains and bands, foodPerDay, START, loot table, calendar, mulberry32 RNG (bit-exact port). The legacy JS campaign keeps running untouched; the Godot world reads the same numbers rather than inventing a second set.

## Acceptance Criteria

- [ ] Start a new campaign; the same seed gives the same world and roster.
- [ ] Travel freely; pause and speeds work.
- [ ] Visit a village; recruit warriors under the posture rule.
- [ ] Buy and sell food; food is consumed daily.
- [ ] Meet a patrol; find a convoy (they move on their own between forts and depot).
- [ ] Trigger an encounter through the contract; apply its consequences once (a second apply is rejected).
- [ ] Save and load; the loaded campaign continues identically, with no duplicated resources or entities.
- [ ] Ignoring a punished village and defending it lead to different world states (test).
- [ ] Presentation can be replaced without touching `scripts/sim/`.

## Systems Index

There is no systems index on this branch. When the 2D direction is confirmed, this spec should become the GDDs for World Simulation, Company and Encounter Contract (`/design-system`).
