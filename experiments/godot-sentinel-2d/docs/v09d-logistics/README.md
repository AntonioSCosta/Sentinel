# SENTINEL V0.9d: Roman logistics and the war of attrition

Rome is stronger in the field but needs to be fed. The praetor's column now carries real rations, eats them every
day, and must find more: from its fort, from a supply convoy sent from the depot, or by taking food from a village.
A small company that burns the column's stores and intercepts its convoys can therefore stop a hunt, force it to wait
or send it home without ever beating it in battle. Rome recovers once the attacks stop.

## What existed and what was extended

Nothing here is a second simulation. Every piece below extends `scripts/campaign/sim/`.

| System | Before | V0.9d |
|---|---|---|
| Forts (`state.forts`) | food, daily eating, starvation, call for a convoy | unchanged; their eating now goes into the ledger |
| Depot | convoys loaded food out of nowhere | `state.rome.depot_food`: fed only by the province (`depot_inflow_day`, up to `depot_cap`); a convoy never carries more than the depot holds |
| Convoys (`kind: convoy`) | depot → fort, escort by attention | can also carry to the column (`for`, meeting point `rv`). What the column cannot take goes on to the convoy's fort. A convoy that turns back unloads into the depot. |
| Tribute / requisition | tribute food reached the fort; requisitioned food vanished | requisitioned food now reaches the fort too. A foraging column eats it on the spot. |
| Praetor | fixed sortie (`sortie_days`) | also `supply {food, carry, from, state, convoy}`: loaded from its home fort, eaten daily, and Rome decides on it |
| V0.9b raid | burnt rations cut `praetor_until` (provisional) | the camp's stores are a real share of `supply.food`; what burns leaves it once, and Rome reacts |
| Intel (`state.intel.known`) | last seen position, men, goal | also `supply: {id, sure}`, a qualitative reading |
| Chronicle, trust/fear/posture | — | new events; a requisition uses the existing `requisitioned` fear |

## The flow of food

```
province ──► depot ──► convoy ──► fort ──► column (sortie)
                         └──────────────► column (supply convoy)
villages ──► tribute / requisition ──► fort         villages ──► foraging ──► column
sinks: eaten (forts, column) · burnt (raids) · captured or wrecked convoys
```

`state.rome.ledger` keeps running totals: province, taken, convoyed, delivered, eaten, column_eaten, lost, convoys
and breakoffs. The tests check the identity
`Δ(food in Rome's hands) = province + taken − eaten − lost` to the hundredth.

## The column's day

Its consumption is `men / 10 × food_per_10_men_day × eat_mult[activity]` (hunting 1.25, camping 1.0, waiting 0.9).
At full strength it carries 10 days of hunting food (30 rations) and leaves its fort at least 3 days of the fort's
own food. Camping or changing activity never adds food.

Each day, `Rome.logistics` (`p` is the column):

1. **Supplied** (at least `low_days`, 3 days of autonomy): carry on. A column that was waiting goes back to hunting.
2. **Low:**
   - If its supply convoy is still loaded and on the road, it waits (`await`, at most `await_hours`). It does not
     break off while that convoy is travelling.
   - If no convoy is assigned, it orders one from the depot (`convoy_1`, the one for its home fort): only the food it
     lacks, taken from the depot.
   - If it has no convoy, the convoy is lost, or the wait times out, it forages the nearest village within
     `forage_km` (never a castro).
3. **Critical** (under one day): it breaks off and goes home (`return`, with `supply` set). If it is fed on the way,
   it resumes the hunt.
4. **At home:** it reloads from its fort. It does not go out again until the fort can feed it.

Rome only uses what it knows: its own stores, whether its own convoy is still on the road, the villages nearby, and
the fire in its camp (a raid calls `logistics` at once). The company's position plays no part. A convoy Rome knows
was lost (captured) adds `route_guard_bonus` men to the next convoys for `route_guard_days`.

The rules live in `data/campaign/world_rules.json` under `logistics`.

## Raids (V0.9b) on real stores

- The request for an `assalto-acampamento` gains `sides[1].supply.stores` (optional). It is half
  (`camp_stores_share`) of what the column carries; the rest is with the men and the mules.
- The tactical raid's grain stores hold exactly that many rations. With nothing to burn there is no stores objective.
- `Encounters._apply_raid` calls `Rome.supplies_burnt`, which never removes more than the column has. The receipt
  applies it only once.
- `_validate_raid` refuses burning more than the stores held (`raid_counts`).
- A night's stores are half of what is left, so the same rations cannot burn twice.
- The old fixed rule (8 rations = 1 day off the sortie, 30 = straight home) is gone. What happens now follows from
  the column's food.

## What the player sees

The praetor's tag on the map and the camp's encounter card show a reading, never a figure:

| Reading | When | Confirmed? |
|---|---|---|
| well supplied | default | estimate |
| supplies seem low | the losses the company itself inflicted this sortie reach 30% of a full load | estimate |
| foraging | requisitioning a village | confirmed (seen or reported) |
| waiting for supplies | halted for its convoy | confirmed when seen halted; estimate while camped |
| falling back | going home | confirmed (estimate while camped) |

Estimates are labelled "(estimate)". Losses the company did not cause (a hungry march, for instance) do not show.
No new permanent buttons were added. The strings are in `en` and `pt-PT` (the project has no Spanish catalogue).

## Balance (`tools/sim_roman_logistics.gd`)

Eight seeds, 60 days each, averages per run (Windows 10, Godot 4.7.2, headless).

| Scenario | sorties | days in field | days hunting | days/sortie | break-offs | column ate | carried by convoys | lost (burnt+captured) | convoys | Rome took from villages | village fear | recovery (days) | ms/day |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| A no interference | 4.0 | 32.0 | 24.9 | 8.0 | 0.0 | 67 | 753 | 0 | 22.8 | 144 | 34.5 | — | 138 |
| B occasional raids | 4.9 | 31.9 | 13.1 | 6.5 | 4.1 | 65 | 836 | 70 | 26.6 | 127 | 34.6 | — | 139 |
| C repeated convoy interceptions | 3.0 | 20.0 | 14.4 | 6.7 | 1.0 | 41 | 0 | 1440 | 55.1 | 355 | 43.3 | — | 131 |
| D coordinated attacks | 5.0 | 31.4 | 13.2 | 6.3 | 4.4 | 54 | 754 | 191 | 27.6 | 182 | 35.4 | — | 139 |
| E recovery after D stops (day 25) | 5.0 | 32.0 | 19.5 | 6.4 | 2.1 | 60 | 780 | 77 | 25.3 | 145 | 34.5 | 1.9 (8/8 recovered) | 141 |

The bench runs the real campaign world with attention held in the praetor band and rumours of the company 30–60 km
from the fort, so the column hunts. The company's attacks use the same calls as `Encounters.apply`
(`supplies_burnt`, `convoy_lost`), and the battles themselves are abstracted as won. The plans are:

- **A:** no interference.
- **B:** one raid every 6 days.
- **C:** every loaded convoy intercepted.
- **D:** a raid every 3 days, plus the column's own supply convoys intercepted.
- **E:** D for 25 days, then nothing.

Reading:

- **Attacks cost real hunting time.** In A the praetor hunts 24.9 days out of 60. Occasional raids (B) bring that
  to 13.1, because after each burnt store the column waits for a convoy or goes foraging. Coordinated attacks (D) give
  13.2, with 4.4 break-offs and 191 rations lost. Rome keeps taking the field (about 5 sorties) but spends it fed,
  not hunting.
- **Intercepting every convoy (C) is the slow siege.** The forts starve, so the praetor takes the field less often (3
  sorties, 20 days) and the forts **requisition much more from the villages** (355 against 144, average village fear
  43.3 against 34.5). The attrition hurts the communities too. That is the price of this strategy, and V0.10 can build
  on it.
- **No neutralisation by a single blow.** One raid on a full column leaves it hunting (test 7). It takes several
  losses in a row before the plan changes.
- **Recovery.** When the attacks stop (E), the column is hunting again with full stores about 1.9 days later in all 8
  seeds, and over 60 days it recovers 19.5 hunting days.
- **No convoy spam.** A captured convoy regroups for 3 days before it loads again, and the depot can only send what
  the province gives it (20 rations a day). C makes 55 convoys, against 23 in A.
- **Cost.** About 138 ms per simulated day, the same as the V0.9b base measured the same way (139.6, best of 3). The
  logistics costs nothing measurable.

## Tests

- `tools/test_roman_logistics.gd` (38 checks) covers:
  - conservation, with and without attacks;
  - eating by men and activity, with no free refills;
  - the sortie drawing on its fort;
  - supply convoy transfer, interception and the guarded road;
  - sabotage limits, and consequences that build up;
  - foraging with real village loss and fear, and recovery;
  - save and load in the middle of a wait, and determinism;
  - what the company can and cannot know, and pre-V0.9d saves.
- `tools/test_raid_objectives.gd` (55): V0.9b on real stores.
- `tools/e2e_campaign_raid.gd`: the real game scene. The card shows the reading, and the stores are lost once.

## Not in V0.9d

Rome's full economy (silver, pay, equipment), logistics for the other forts' patrols, siege of forts, building
villages and the company's full economy all belong to later versions (V0.10 villages).

## Visual evidence

- `c01_encounter_card.webp`: the card reads the camp's supplies ("well supplied (estimate)"), the real scene.
- `l01_praetor_seen_foraging*.webp` and `l02_praetor_estimate_after_raid*.webp`: the map tag, staged (the column is
  placed next to the company) to show a confirmed and an estimated reading.
