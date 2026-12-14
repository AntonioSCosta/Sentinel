# Quick Design Spec: World Experience V2 — exploration, identity, company, rewards, pacing

**Type**: Addition (a set of additions to the open-world campaign)
**System**: Open-world campaign, `experiments/godot-sentinel-2d/scripts/campaign/`
**GDD Reference**: no GDD (workflow minimal). Builds on `design/quick-specs/open-world-resistance-v1-2026-12-14.md`,
which it does not contradict, and on the owner's V2 brief (P1–P5).
**Date**: 2026-12-14

## Change Summary

The integrated open world (f98276f) works but plays like a tool. V2 makes travelling worth it:

- places start unknown;
- people tell rumours;
- the land keeps traces of what happened;
- Rome collects tribute even when the player sits still;
- each settlement wants and offers different things.

The company becomes a visual roster. A battle's return is summed up in a few chips. Pacing is tuned from measured
numbers. There is no new combat, map engine or campaign: same contract v1, same save format, with optional fields
filled on load.

## Motivation (measured, `tools/pacing_report.gd`, 8 seeds × 30 days, before V2)

| Player | Problem |
|---|---|
| Passive (rests) | 0 encounters, 0 threats, Rome never leaves *rotina*, longest quiet stretch **317 h** (13 days). |
| Active (visits villages, fights when not outnumbered) | **125 encounters** in 30 days (up to 256), 23 dead, *pretor* reached in 8/8 seeds. |
| Active, cause | Mostly `campo-aberto/roman/*/pursue`: a pursuer re-contacts as soon as the 6 h cooldown ends. The praetor hunts without end. |

## New Rules

### P1 Exploration and discovery
1. Each site is `unknown`, `rumoured` (marker and name, no details) or `known`. Start values come from data. A site
   becomes known when the company comes within sight of it. Unknown refuges give no haven.
2. **Hidden paths.** Two region cells sets, a goat pass and river shallows, are drawn as mountain or river and are
   closed to the company until discovered. They are always closed to Romans. A path is discovered from a rumour or a
   settlement secret. A *batedor* in the company or the *montanhês* trait finds it within 1 km.
3. **Rumours.** Entering a settlement (at most once per day each) yields rumours by posture: committed and friendly 2,
   neutral and fearful 1, collaborating 0 (with a chance of denouncing the company to Rome). Rumours are drawn with the
   campaign RNG from the true state, in this order of preference:
   - a threat to a settlement;
   - a convoy, with its cargo, destination and when it leaves;
   - an unknown site;
   - a patrol route;
   - a fort's hunger;
   - a hidden path.

   Each rumour sets intel and expires.
4. **Traces.** World events leave traces: wheel ruts while convoys travel, ashes after raids, cold campfires where
   patrols rest, deserters' tracks from a starving fort. The company reads a trace by coming within half its sight
   range. Reading gives a chronicle line and intel: a fresh rut reveals the convoy, a campfire the patrol's route,
   deserters the fort's hunger. Traces expire after a few days.
5. **Tribute collectors.** Every `tribute.days`, each fort sends a patrol to collect from one village (it skips burnt
   villages, villages already raided and the castro). On arrival the patrol takes `share` of the village's food and
   carries it as cargo, and the village loses trust (`tribute.trust`, from `communities.js`). Then it goes home and
   feeds the fort. Stopping the patrol before it arrives is a village defence. Catching it on the way back is a convoy
   assault, and the cargo can be given back.
6. **Convoy manifests.** Convoys load one of several weighted manifests (grain, pay chest, arms, wine and oil), and
   rumours and the encounter card name it.

### P2 Settlement identity (`settlement_profiles` in `world_rules.json`)
Each settlement reuses its office and chief from `communities.js` and adds data:

- price multiplier and largest purchase;
- recruit archetypes and the XP recruits start with;
- multiplier on trust gains;
- extra rumours and extra news range;
- whether it is a haven;
- how strongly Rome targets it for tribute;
- one **secret** offered at a posture threshold (a hidden path, a site, or a one-time band of warriors).

Forts have profiles too:

- an eating multiplier: the high fort starves sooner;
- the weak point a scouting report reveals.

Each profile has a `local_scene` field: the path of a future Astra local map. The HUD offers "Enter" only when the
path exists. V2 ships none, and adds no map engine.

### P3 Visual company
The text roster becomes columns by group. Each warrior is a card:

- the VauArt figure of their role and look (the same face as in battle);
- name and rank pips, plus XP, health and morale bars;
- specialty (archetype and trait) and equipment icons;
- a wounded overlay.

Drag a card to another column to regroup it. Click it for details and to give it equipment. Above 24 warriors the cards
switch to a compact layout, and filters (all, fit, wounded) keep dozens manageable.

### P4 Return from battle
When a result is applied, a strip of chips appears under the top bar for 10 s (a click dismisses it). Each chip shows
one change, taken from the receipt's consequences and the chronicle since the encounter froze:

- food, silver and loot;
- new volunteers and promotions;
- villages saved;
- fame and Rome's band;
- new rumours.

The same changes stay visible in the world: badges on the cards, marks on the map. There is no modal report.

### P5 Pacing
- After an encounter closes, the Roman party disengages: a pursuer or investigator returns home. It cannot spot the
  company again during the cooldown (`encounter.cooldown_hours` 6 → 12).
- The praetor sorties for `praetor.sortie_days` (6). On return Rome's attention drops by `praetor.relief`. The praetor
  stays home for `praetor.rest_days` (8) before sortieing again.
- Rome's attention (added during tuning, see `docs/PACING-V2.md`):
  - being seen raises attention only up to `rome.sighting_cap` (40): sightings make Rome watchful, never punitive.
    Deeds (convoys, beaten patrols, denunciations) go past the cap;
  - besides the flat decay, `rome.decay_share` (6 %) of the attention fades each day, plus `rome.quiet_decay` (4) on a
    day without a sighting;
  - a weak patrol calls others to investigate only on a new sighting and only from *vigilância* up.
- Rumour messengers: a settlement that talks (posture with `per_posture` > 0) within `rumours.messenger_km` may send
  news once a day; the chance grows with the days since the last messenger (`messenger_chance` × days), so a band
  lying low still hears something every two days. Rumours already remembered are not told again.
- One campfire trace per patrol per night; ashes of a round the band already knows say nothing new.
- An empty convoy going back to the depot is not an encounter. A beaten convoy goes `back`, not `return`.
- Targets (scripted players, 8 seeds × 30 days):
  - passive player (rests): longest quiet stretch ≤ 48 h and at least 2 threats to villages;
  - careful player (roams the villages, takes convoys and defends villages, avoids open-field fights): 15–45
    encounters, *pretor* reached in at most half the seeds;
  - aggressive player (fights everything it can beat): the praetor is expected. That is the consequence of the
    style, not a punishment that removes the other styles.

## Tuning Knobs (all in `data/campaign/world_rules.json`)

| Knob | Default | Range | Why |
|---|---|---|---|
| `exploration.start_known` / `start_rumoured` | see file | site ids | What a Lusitanian band would already know. |
| `rumours.per_posture` | 2/2/1/1/0 | 0–3 | Friendlier people talk more. |
| `rumours.days` | 3 | 1–7 | How long a rumour stays useful. |
| `rumours.denounce_chance` | 0.5 | 0–1 | Risk of asking collaborators. |
| `traces.days`, `traces.rut_hours`, `traces.max` | 3, 3, 40 | — | Freshness and how many there can be. |
| `tribute.days`, `share`, `trust` | from `communities.js` (10, 0.3, −5) | — | Reused rule. |
| `encounter.cooldown_hours` | 12 | 6–24 | Pursuit loops. |
| `praetor.sortie_days`, `rest_days`, `relief` | 6, 8, 15 | — | The praetor is a climax, not weather. |
| `settlement_profiles.*` | see file | — | Identity. |
| `rome.sighting_cap` | 40 | 25–74 | Seen is not punished; deeds are. Must stay under *castigo* (50). |
| `rome.decay_share`, `rome.quiet_decay` | 0.06, 4 | 0–0.15, 0–8 | Alarm is hard to sustain; lying low pays. |
| `rumours.messenger_km`, `messenger_chance` | 12, 0.5 | — | News reaches a hidden band. |
| `patrol.investigate_km` | 6 (was 9) | 3–9 | Fewer patrols drawn to every sighting. |

## Affected Systems

| System | Impact | Action |
|---|---|---|
| Encounter contract v1 | `sides[1].cargo` is also filled for a tribute patrol carrying goods (the field already exists, so the schema is unchanged). | Doc note in `contracts/encounter_request.v1.md`. |
| Save v1 | New optional state fields. | `SaveGame` fills the defaults on load; a V0.3 save fixture is tested. |
| Battle bridge | None. A tribute patrol with cargo uses the existing convoy-assault path. | Test. |
| JS campaign | None. Rules are only read through the export. | — |

## Acceptance Criteria

- [x] A new campaign shows only known and rumoured sites. Walking reveals the others.
- [x] Entering a friendly village yields rumours that point to real, current things, and they expire.
- [x] A hidden path is closed until discovered and open afterwards. Romans never use it.
- [x] Traces appear after events and give intel when read (ruts and campfire tested; deserters and raid traces are
      exercised by the pacing runs, not by a dedicated test).
- [x] Tribute collectors threaten villages without any player action. Intercepting them changes the outcome.
- [ ] The settlement profiles change prices, recruits, rumours, haven and secrets: prices, recruits and the local
      scene field are tested; rumour bonus, haven and secrets are implemented but not yet covered by their own tests.
- [x] The company panel shows each warrior's sprite, equipment, wounds, XP, morale and specialty, and supports
      regrouping by drag (drag verified by code path and the G button; drag itself not automated).
- [x] After a battle, a reward strip lists what changed, without a modal.
- [ ] The pacing targets above are met and the report is in `docs/PACING-V2.md`: the report is there and the passive
      and praetor targets are met, but the careful player averages 47.5 encounters (target 15–45; 40 of them are
      withdrawals from patrols the script cannot see coming).
- [x] No regression: the 24 world tests, the 57 transition tests and the encounter contract pass, and the V0.3 save
      loads.

## Systems Index

There is no systems index (workflow minimal). This spec is the design record for V2.
