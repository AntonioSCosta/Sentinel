# SENTINEL V0.9b — Raid objectives and the campaign raid

V0.9a made the night raid possible. V0.9b gives it a purpose. A small company can now burn a Roman camp's
provisions, free captives or carry off arms, and withdraw. Each gain changes the campaign once, and no Roman has
to die for it. Destroying the garrison is never required.

## Playing it

- **Free play:** in the Hybrid Combat menu choose **Roman Camp — Night Raid**, then Mode A or Mode B.
- **Campaign:** follow the praetor's column until it camps at night. The encounter card then offers **Night raid**
  next to **Fight**. The raid uses the company's own warriors against the praetor's own men, so it is not a
  separate campaign.

1. **Raid plan.** The raid starts paused on a small panel showing:
   - the watch groups the band can actually see (the rest of the garrison stays hidden);
   - the camp's state;
   - one button for each objective the band already knows about.

   Pick a priority, then press **GO** (Space). Every later pause opens the plan again, so the priority can change
   during the raid. No permanent button is added to the dock.
2. **Objectives are contextual.** Send a band onto the ring and the work happens while its warriors stand there,
   unhurried and not fighting. A band anchored on the ring counts even if its formation spreads past it.
3. **Withdraw with V whenever you like.** One objective is enough.

| Objective | Entity in the camp | Action | Counts | Risk |
|---|---|---|---|---|
| Grain stores | `supply_awning` | Abstract sabotage: 12 s for one worker, faster with up to 3. | 40 rations, destroyed in proportion to the work | The fire lights the spot (raiders there are seen at day range). The smoke raises the alarm 35 s after the first spark. Locked once the camp is mobilised. |
| Captives' pen | stakes by the east wall | Cut them loose (5 s). They then follow the band that freed them. | held → freed → evacuated → not recovered | Hidden until a warrior sees it. An escorting band moves at ×0.8 and is seen at ×1.3 range. If that band falls, the captives are not recovered. |
| Smithy arms | `smith` | 3 s per item. Each warrior carries one. | Limited stock of 6 items; the goal is 3 | Items count only once their carrier leaves the field. A fallen carrier's item is lost. The smithy is guarded from the alarm on. |
| Praetor's tent | command tent | Scout it (V0.9a). | done or not | — |

Fires do not spread and structures are not destroyed. The visuals are simple: burning blobs on the stores, captives
at their stakes or trailing their escort, a small bundle over each warrior carrying arms, and progress rings and
labels. Only objectives the band has found are drawn.

## Outcomes

| Outcome | When |
|---|---|
| **Complete success** | The priority objective is fully met: all stores burnt, all captives out, the goal's arms out, or the tent scouted. |
| **Partial success** | Something was gained, but not the full priority. |
| **No objective met** | The band withdrew with nothing. |
| **Military defeat** | Viriato fell, or most of the band was lost. |

These outcomes are recorded alongside the V0.9a withdrawal (organised or under pressure). The end screen shows what
was gained. Staying on to finish a second objective has real costs: the smoke clock, guarded depots, a slower and
more visible escort, and dawn after 8 minutes.

## Generic objective model

The objectives come from data: `data/scenarios/roman-camp-raid.json`, keys `objectives` and `profiles`. Each one has:

- `id`, `kind` (stores | prisoners | arms) and `label`;
- the associated `entity` (a camp prop), `pos` and `radius`;
- availability: `known` (briefed, or else found by sight) and `until_alert` (the alert level that locks it);
- completion settings for its kind (`amount`, `count`, `items` with `goal`, `work_s`);
- `reward` and `consequence`.

At runtime it also carries `state` (hidden | available | locked | done) and `progress`.

`profiles` choose which objectives a camp has, so camps differ. `default` and `praetor` have all three;
`patrol_camp` has only stores. The campaign sets the captive count, and a camp holding no captives has no pen.
A new kind adds a branch in `RaidWatch._update_goals`, `gained()` and `fulfilled()`.

## Campaign integration

1. **Contact.** `Encounters.freeze` adds `sides[1].captives = {count, from[]}` to `assalto-acampamento` requests.
   This is an additive field: 2 captives per punished village, at most 4.
2. **Card.** `HybridCampaignAdapter.raid_possible(req)` is true for a night contact with the praetor's camp. The
   card button calls `GameRoot.fight(true, "raid")`, and `HybridMain.campaign_approach = "raid"`.
3. **Encounter.** `apply_raid(camp, data, raid_options(req))`, where `raid_options` returns profile = party kind,
   army_id = party id and the captives. Then `to_encounter(req, rules, base, "raid")`. The request's legionaries and
   velites fill the raid posts by role, and every man keeps his request group id. The warriors are the company's own.
4. **Result.** `to_result` puts the raid block in `telemetry.raid` and the recovered arms in `loot`. The existing
   loot path adds them to the company exactly once.
5. **Apply.** This runs inside `Encounters.apply`, which closes a receipt per encounter id, so it happens once,
   including after save and load:
   - Every 8 rations burnt cut the praetor's sortie by one day (`state.rome.praetor_until`). At 30 or more he turns
     home.
   - Evacuated captives go back to their villages as volunteers (the existing recruitment pool, capped by youth),
     and trust rises by 4.
   - Fame: +6 for a complete success, +3 for a partial one. A raid that gained something gives victory morale, not
     defeat morale.
   - `receipt.raid` records the camp and army, outcome, priority, rations, captives, arms, losses and withdrawal.
6. **Validation** (`Encounters._validate_raid`). The army id must match the request. Counts must not be negative,
   and no more captives may come out than the camp held. The arms must equal `loot` (no duplication).

The values live in `data/campaign/world_rules.json` under `raid`.

## Result contract — `sentinel.raid.result/1`, fields added only

`{withdrawal, alert_max, alarm_at_s, alarm_reason, first_suspicion_s, silenced, night, objectives[], camp{id, army_id},
priority, priority_initial, outcome, provisions_destroyed, prisoners{held, freed, evacuated, not_recovered},
equipment_recovered[], equipment_lost[], losses{lusitanian_dead, roman_dead}}`

Each `objectives[]` row has `{id, kind, label, entity, known, reward, consequence, gained, state: done|partial|missed|hidden, progress}`.
Kind-specific fields are added on top (`amount/destroyed`, `held/freed/evacuated`, `recovered/left/goal`).

## Design decisions

- **Contextual work instead of new buttons.** The only new UI is the temporary raid plan and the card's Night raid
  button.
- **Hidden objectives stay hidden.** The pen is found by sight. Before the first tick the band sees only what it can
  see (V0.9a showed every Roman at tick 0, which was harmless then because nobody planned on a paused frame).
- **Priority can change, and both values are kept.** "Complete" means the final priority was met, and
  `priority_initial` records the briefed one. This allows adapting the plan, and a later economy PR can reward the
  original aim if it wants to.
- **Recovered means it left the field.** Freed captives and carried arms are worth nothing until they are out.
- **Burnt provisions are counted when burnt.** The fire cannot be undone.
- **The raid is a choice, not a replacement.** By night the same camp can be assaulted or raided. By day it can only
  be assaulted, and every other encounter is unchanged.

## Code

- `scripts/hybrid/raid_watch.gd`:
  - goals: discovery, availability, work, carry and escort, drop on death, extraction;
  - grading: `gained`, `fulfilled`, `raid_outcome`;
  - `set_priority`, `known_objectives`, the result, the status line.
- `hybrid_sim.gd`: `Fighter.raid_carry`, `Squad.raid_escort`, escort speed in both control modes, and the
  extraction hook.
- `hybrid_encounter_adapter.gd`: `apply_raid(enc, data, opts)` and `raid_objectives`.
- `hybrid_main.gd` and `hybrid_hud.gd`: the raid plan (opens paused, priority buttons, GO), the raid summary on the
  end screen, and `campaign_approach`.
- `hybrid_renderer.gd`: `_draw_raid_goals`.
- `scripts/bridge/hybrid_campaign_adapter.gd`: `raid_possible`, `raid_options`, the raid approach in
  `to_encounter`, and the raid block and loot in `to_result`.
- `scripts/campaign/sim/encounters.gd`: `captives`, `_validate_raid`, `_apply_raid`, and `receipt.raid`.
- `scripts/game_root.gd` and `scripts/campaign/view/hud.gd`: the Night raid button.
- Strings: `ui.enc.night_raid` and `ui.enc.raid_hint` in `en` and `pt-PT`.

## Validation (Windows 10, Godot 4.7.2, GTX 1060, OpenGL 3.3)

- `tools/test_raid_objectives.gd`, headless, 51 checks:
  - each objective on its own, and several in one raid;
  - partial success, no gain, and defeat;
  - freeing without evacuating;
  - no duplication of arms (stock conserved, dropped on death);
  - hidden information;
  - risk: the smoke alarm, guarded depots, and an escort that is more visible;
  - same seed, same result;
  - campaign: a real praetor's camp at night with a punished village, the company and army conserved, applied once,
    refused a second time, kept through save and load and still refused afterwards.
- `tools/test_camp_raid.gd`: the V0.9a checks, 49/49.
- `tools/test_hybrid_scene_load.gd`: the real scene. It checks each raid script on its own, because a parse error in
  `raid_watch.gd` surfaces as "Could not resolve external class member raid" in `hybrid_main.gd`. It also starts the
  raid from the menu (it opens paused on its plan) and O Vau.
- `tools/play_camp_raid.gd -- --plan=arms`, through the real UI: the plan, the priority, GO, the Bears in by the north
  gate, 3 arms taken and carried out, complete success with 30 of 30 Romans alive. The `quiet` and `loud` V0.9a plans
  still pass.
- `tools/e2e_campaign_raid.gd`, through the real game scene: a campaign contact, the card's Night raid, the plan,
  arms carried out, the receipt, items added to the company, a second application refused, back on the map.
- Screenshots are in this folder: `arms_*`, `campaign_*`, and `staged_*`. The `staged_*` captures are posed (the
  watch is blinded) to show the burning stores and the escorted captives.

## Not in V0.9b

- Roman logistics: only the praetor's sortie length reacts.
- The full economy.
- Fire spreading, destroyed structures, captured standards.
- New models, and any overhaul of the graphics or of combat.
- Spanish: the project's localisation system has only `en` and `pt-PT`. The new campaign strings use it.
- The Hybrid Combat HUD has no localisation layer yet and stays in English, like the rest of it.
