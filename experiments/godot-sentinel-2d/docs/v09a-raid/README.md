# SENTINEL V0.9a — Night raid on a Roman marching camp

A new encounter type, `camp_raid`, on the existing Roman marching camp map. The raid starts with no battle: the
garrison is asleep, a few sentries and two patrols keep watch, and the player decides how close to go and when to
leave. Conventional encounters (`camp_assault` and the rest) are unchanged.

## Playing it

Hybrid Combat menu: **Roman Camp — Night Raid** (assault row), then Mode A or Mode B.

- Objective: scout the praetor's tent (stand a warrior inside the ring for 4 s). The ring fills as you watch.
- All bands start **sneaking** (◌ on the squad card). **T** toggles sneaking for the selected bands and Viriato:
  about half the detection range, 55 % speed, no running. Fighting breaks it; you re-enter it yourself.
  A sneaking band only strikes back at a man who attacks it.
- **V Withdraw** sends the selected bands to the nearest exit. Withdrawing without killing anyone is a valid end.
- Dawn ends the night after 8 minutes: the camp then sees by daylight and the alarm sounds.
- No trap planning in a raid.

## What the player sees

- Sentries carry torches, so they are visible from far away. Their view cone (night sight) and a dashed
  "sneak range" arc are drawn while the camp has no alarm. Patrols and tents are only shown once your warriors can
  see them; sleeping tents show `zzz`.
- `?` over a watcher that is suspicious or investigating, `!` once it has raised the alarm. A fading "last seen"
  mark stays where an enemy group was last observed.
- An eye-shaped arc over a warrior who is being noticed (how close the watch is to spotting him).
- The top bar shows the camp state **as far as your warriors can know it**: Calm / Suspicious / Investigating
  while a watcher is in view, then Alarm / Mobilised, which the whole valley hears.

## Rules

- **Perception (Romans):** range × facing × line of sight. Night sight 105 px, day 175 px, 100° cone, 26 px
  hearing in every direction. Sneaking ×0.5, running or retreating ×1.35, cover ×0.45. Firelight (the hearth)
  and fighting use day range. Towers see over the first 44 px of palisade. Tiles that block movement block sight.
- **Alert:** each watcher's suspicion rises while it sees someone and decays otherwise. 0.25 = Suspicious,
  0.55 = Investigating (the nearest patrol walks to the spot, looks around for 6 s, then resumes its route),
  1.0 = Alarm. Alarm also comes from: a wounded Roman shouting (1.2 s), a kill seen by an awake Roman or heard by
  sleepers, a body found, a sleeper woken by a footstep, dawn. Alarm becomes Mobilised after 12 s.
- **Garrison:** before the alarm, tents sleep and only hear. At Alarm, sentries and patrols hunt the raiders they
  know about, tents form up at their posts facing the sighting. Mobilised, everyone sweeps outward from the last
  known position. Romans never use positions they have not seen (`rom_known_t`).
- **Silent takedown:** a kill with no awake witness in sight and no sleeper in earshot stays silent until the body
  is found.
- **Withdrawal:** when no warrior is left on the field: more than half out alive = WITHDRAWAL, otherwise DEFEAT.
  *Organised* if the camp never raised the alarm, or did but the band got out with no losses, no panic, no rally
  and no fight after the alarm; otherwise *under pressure*. Viriato falling is DEFEAT; destroying the garrison is
  VICTORY. The campaign reads WITHDRAWAL as `retirada` (unchanged adapter).

Values: `data/scenarios/roman-camp-raid.json` (`perception`, posts, routes, objective, lights).

## Result contract

`stats.raid` (`sentinel.raid.result/1`):
`{withdrawal, alert_max, alarm_at_s, alarm_reason, first_suspicion_s, silenced, night, objectives:[{id, kind,
label, progress, state: done|partial|missed}]}`. New objective kinds (fires, prisoners, stores) add entries to
`objectives` without changing the format.

## Code

- `scripts/hybrid/raid_watch.gd` — the raid rules (perception, alert, Roman orders, end and result). Created by
  `HybridSim` only when `mission_kind == "camp_raid"`; every other mission runs the old code path.
- `hybrid_sim.gd` — raid fields on Fighter/Squad, stealth speed, sneaking self-defence, Roman target limits,
  hooks into damage, end check, AI tick; a warrior stuck on a rock in a raid walks a nav detour to its slot.
- `hybrid_encounter_adapter.gd` — `apply_raid()` overlays the raid on the camp encounter.
- `hybrid_main.gd`, `hybrid_hud.gd`, `hybrid_renderer.gd` — menu entry, T key, contextual buttons, alert colour,
  cones and marks, WITHDRAWN end title.

## Validation

- `tools/test_camp_raid.gd` (headless, 49 checks): start without combat, patrols, perception, unseen crossing,
  partial sighting → investigation → settle, alarm → form up → mobilise → sweep, no hidden information, silent and
  witnessed kills, stealth rules, three withdrawal outcomes, result contract, campaign mapping, same seed = same raid.
- `tools/play_camp_raid.gd` drives the real scene with clicks and key presses (no direct sim calls):
  `xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tools/play_camp_raid.gd -- --out=DIR --plan=quiet|loud`.
  Screenshots here: `quiet_*` (round the east side unseen, scout the tent, spotted by the courtyard patrol, out
  under pressure) and `loud_*` (upright band at the gate: suspicion, alarm, mobilisation, withdrawal).

- Every other `tools/test_*.gd` and `e2e_*.gd` gives the same result as the base branch (`e2e_hybrid` has the same
  2 failures and `test_micro` the same exit code there).
- Sim cost per 60 Hz step, headless, 90 s, best of 3: camp assault 1.57 ms (base) / 1.57 ms (this branch); raid
  2.15 ms idle, 2.39 ms with an alarm and a fight (30 Romans instead of 24, plus perception every 0.15 s).

Not validated: Windows build, GPU rendering, real players. Software rendering only (llvmpipe).

## Not in V0.9a

Campaign requests still open the night camp as an assault (`camp_assault`); raids are free-play only. Fires,
prisoners, theft, Roman logistics and economy are out of scope.
